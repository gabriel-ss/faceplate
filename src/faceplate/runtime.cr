require "./parser/dispatcher"
require "./parser/matcher"
require "./help/renderer"
require "./style"
require "./sources/env"
require "./builtin"
require "./completion_engine"
require "./macros/artifacts"

module Faceplate
  module Runtime
    extend self

    def populate(instance : Command, dispatch : Parser::DispatchResult, env : Hash(String, String), *, for_execution = false) : Array(ActionInfo)
      matcher = Parser::Matcher.new(instance, dispatch)
      begin
        matcher.match
      rescue err
        Sources.apply_env(instance, env, recovering: true) if for_execution && !err.is_a?(Sentinel)
        raise err
      end
      Sources.apply_env(instance, env)
      instance.__faceplate_mark_populated
      matcher.pending_actions
    end

    def validate(instance : Command) : Nil
      instance.check_required
      instance.check_groups
      instance.check_flag_constraints
      instance.__faceplate_run_validators
    end

    def run(
      app : Command.class,
      argv : Array(String) = ARGV.dup,
      env : Hash(String, String) = ENV.to_h,
      stdin : IO = STDIN,
      stdout : IO = STDOUT,
      stderr : IO = STDERR,
      program_name : String? = nil,
    ) : Int32
      display_name = Text.scrub_command_name(program_name || File.basename(PROGRAM_NAME))
      if argv.first? == "__faceplate_complete" && argv[1]? == "--"
        {% if ::Faceplate::Command.all_subclasses.any? { |cmd| cmd != ::Faceplate::Builtin::CompletionCommand && cmd.has_constant?("FACEPLATE_COMPLETION_PROTOCOL") } %}
          return CompletionEngine.handle(app, argv[1..], stdout, env, program_name: display_name)
        {% else %}
          return 0
        {% end %}
      end

      previous_colorize = Colorize.enabled?
      dispatcher = Parser::Dispatcher.new(app, argv, display_name)
      begin
        Style.configure_for(stdout, env)
        dispatch = begin
          dispatcher.resolve
        rescue err : ParseError
          dispatcher.result?.try { |prefix| scan_early(prefix, argv, env, stdin, stdout, stderr, partial: true) }
          raise err
        end
        scan_early(dispatch, argv, env, stdin, stdout, stderr)
        instance = dispatch.leaf.new
        instance.__faceplate_inject_io(stdin, stdout, stderr)
        execute(instance, dispatch, env)
      rescue err : ShowHelp | ShowVersion | EmitArtifact
        if resolved = dispatcher.result?
          render(resolved, err, stdout, stderr, env)
        else
          render_uncaught_exception(err, stderr, env)
        end
      rescue err : ParseError
        print_error(stderr, env, err.message.to_s)
        2
      rescue err : Exit
        report_exit(err, stderr)
      rescue err
        render_uncaught_exception(err, stderr, env)
      ensure
        Colorize.enabled = previous_colorize
      end
    end

    private def scan_early(dispatch : Parser::DispatchResult, argv : Array(String), env : Hash(String, String),
                           stdin : IO, stdout : IO, stderr : IO, *, partial = false) : Nil
      matcher = Parser::Matcher.new(nil, dispatch)
      begin
        matcher.match
      rescue ParseError
        partial = true
      end
      schema = dispatch.leaf.schema
      unless matcher.pending_actions.empty?
        context = ActionContext.new(schema, dispatch.path_names, argv, env, stdin, stdout, stderr, resolve_version(dispatch.path))
        matcher.pending_actions.each do |action|
          handler = action.early_handler || raise InternalError.new("missing early handler for #{action.name}")
          handler.call(context)
        end
      end
      return if partial
      matcher.artifacts.check(schema, matcher.positionals_seen, matcher.first_positional)
      if matcher.positionals_seen == 0 && schema.has_subcommands? && !schema.has_own_call?
        raise ShowHelp.new(implicit: dispatch.leaf.__faceplate_requires_subcommand?)
      end
    end

    private def execute(instance : Command, dispatch : Parser::DispatchResult, env : Hash(String, String)) : Int32
      called = false
      preserve = true
      begin
        actions = populate(instance, dispatch, env, for_execution: true)
        actions.each { |action| instance.__faceplate_fire_action(action.name) }
        validate(instance)
        schema = dispatch.leaf.schema
        if !schema.has_own_call? && schema.fields.any? { |field| !field.builtin_kind }
          raise InternalError.new("#{dispatch.leaf} has no `call` method. Use `.parse` or define `call`.")
        end
        instance.__faceplate_run_before_hooks
        called = true
        code = Faceplate.clamp_exit_code(instance.call || 0)
        preserve = code != 0
        code
      rescue err : Sentinel
        preserve = !(err.is_a?(Exit) && err.code == 0)
        raise err
      rescue err
        instance.__faceplate_run_on_error_hooks(err)
        raise err
      ensure
        instance.__faceplate_run_after_hooks(preserve) if called
      end
    end

    private def print_error(stderr : IO, env : Hash(String, String), message : String) : Nil
      prefix = Style.render("error:", on: stderr, codes: %w[31 1], env: env)
      stderr.puts "#{prefix} #{Text.flatten_controls(message)}"
    rescue IO::Error
    end

    private def report_exit(signal : Exit, stderr : IO) : Int32
      if (message = signal.message) && !message.empty?
        stderr.puts Text.flatten_controls(message)
      end
      signal.code
    rescue IO::Error
      signal.code
    end

    private def render_uncaught_exception(err : Exception, stderr : IO, env : Hash(String, String)) : Int32
      print_error(stderr, env, err.message.presence || err.class.name)
      stderr.puts err.inspect_with_backtrace unless env["FACEPLATE_BACKTRACE"]?.to_s.empty?
      1
    rescue IO::Error
      1
    end

    private def resolve_version(path : Array(Command.class)) : String?
      path.reverse_each.find_value(&.schema.version)
    end

    private def render_path(dispatch : Parser::DispatchResult, signal : Sentinel)
      path = dispatch.path.dup
      names = dispatch.path_names.dup
      if path.size > 1 && {Builtin::HelpCommand, Builtin::VersionCommand, Builtin::DocsCommand, Builtin::ManCommand, Builtin::CompletionCommand}.includes?(path.last)
        path.pop
        names.pop
      end
      if signal.is_a?(ShowHelp) && dispatch.leaf == Builtin::HelpCommand
        signal.target_path.each do |segment|
          schema = path.last.schema
          child = schema.find_subcommand(segment) || raise ParseError.unknown_command(segment, schema, "subcommand")
          path << child.klass
          names << child.canonical
        end
      end

      {path, names}
    end

    private def render_text(dispatch : Parser::DispatchResult, signal : Sentinel) : String
      path, names = render_path(dispatch, signal)
      version = resolve_version(path)
      case signal
      when ShowHelp     then path.last.format_help(path.last.schema, names, version)
      when ShowVersion  then version || "unknown"
      when EmitArtifact then signal.render(path.last, names, version)
      else                   raise signal
      end
    end

    private def render(dispatch : Parser::DispatchResult, signal : Sentinel,
                       stdout : IO, stderr : IO, env : Hash(String, String)) : Int32
      implicit = signal.is_a?(ShowHelp) && signal.implicit?
      target = implicit ? stderr : stdout
      Style.configure_for(target, env) if signal.is_a?(ShowHelp)
      target.puts render_text(dispatch, signal)
      target.flush
      implicit ? 2 : 0
    rescue err : Exit
      report_exit(err, stderr)
    rescue err : ParseError | CommandNameError
      print_error(stderr, env, err.message.to_s)
      2
    rescue err : IO::Error
      return 0 if err.os_error == Errno::EPIPE
      render_uncaught_exception(err, stderr, env)
    rescue err
      render_uncaught_exception(err, stderr, env)
    end
  end

  abstract class Command
    def self.parse(argv : Array(String) = ARGV, env : Hash(String, String) = ENV.to_h)
      dispatch = ::Faceplate::Parser::Dispatcher.new(self, argv).resolve
      instance = {% if ([@type] + @type.ancestors).any? { |ancestor| ancestor < ::Faceplate::Command && !ancestor.constant("FACEPLATE_SUBCOMMANDS").empty? } %}
                   dispatch.leaf.new
                 {% else %}
                   new
                 {% end %}
      ::Faceplate::Runtime.populate(instance, dispatch, env)
      if dispatch.leaf.schema.has_subcommands? && !dispatch.leaf.schema.has_own_call?
        raise ::Faceplate::ParseError.new("missing subcommand for #{dispatch.path_names.last.inspect}")
      end
      ::Faceplate::Runtime.validate(instance)
      instance
    end

    def self.run(
      argv : Array(String) = ARGV.dup,
      env : Hash(String, String) = ENV.to_h,
      stdin : IO = STDIN,
      stdout : IO = STDOUT,
      stderr : IO = STDERR,
      program_name : String? = nil,
    ) : NoReturn
      ::exit(::Faceplate::Runtime.run(self, argv, env, stdin, stdout, stderr, program_name))
    end
  end
end
