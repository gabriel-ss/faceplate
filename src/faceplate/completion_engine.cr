require "./parser/lexer"
require "./completion_context"
require "./builtin"

module Faceplate
  module CompletionEngine
    extend self

    FILE_COMPLETION_STATUS = 100

    private record Request, lexed : Parser::Lexer::Result, argv : Array(String), env : Hash(String, String) do
      def context : CompletionContext
        CompletionContext.new(lexed, argv, env)
      end
    end

    def handle(app : Command.class, args : Array(String), stdout : IO, env : Hash(String, String) = ENV.to_h, program_name : String? = nil) : Int32
      return 0 unless args.first? == "--" && args.size > 1
      current = args.last
      prior = args[1...-1]
      lexed = Parser::Lexer.lex(app, prior, program_name)
      klass = lexed.leaf
      request = Request.new(lexed, prior, env)

      if field = lexed.pending_value.try(&.field)
        return emit_value_candidates(request, field, current, "", stdout)
      end

      unless lexed.end_of_opts
        if current == "-" || Parser::Lexer.option_like?(current, klass)
          return complete_option(request, current, stdout)
        end
        emit_subcommand_names(klass, stdout) if lexed.positionals_seen == 0
      end

      complete_positional(request, current, stdout)
    rescue ex
      raise ex unless env["FACEPLATE_COMPLETE_DEBUG"]?.to_s.empty?
      0
    end

    private def complete_positional(request : Request, current : String, stdout : IO) : Int32
      lexed = request.lexed
      if lexed.leaf == Builtin::HelpCommand && lexed.path.size >= 2
        return complete_help_target(request, stdout)
      end
      lexed.leaf.schema.arguments.each_with_index do |argument, index|
        next unless index == lexed.positionals_seen || argument.multi?
        return emit_value_candidates(request, argument, current, "", stdout)
      end
      0
    end

    private def complete_help_target(request : Request, stdout : IO) : Int32
      lexed = request.lexed
      verb = lexed.tokens.reverse_each.find!(&.kind.verb?)
      node = lexed.path[-2]
      request.argv[(verb.argv_index + 1)..].each do |segment|
        next if segment.starts_with?('-')
        node = node.resolve_subcommand(segment) || return 0
      end
      emit_subcommand_names(node, stdout)
      0
    end

    private def complete_option(request : Request, current : String, stdout : IO) : Int32
      klass = request.lexed.leaf
      if current.starts_with?("--")
        name, separator, partial = current[2..].partition('=')
        unless separator.empty?
          return 0 unless field = klass.schema.find_by_long(name)
          return 0 if field.accumulate?
          return emit_value_candidates(request, field, partial, "--#{name}=", stdout)
        end
      elsif current != "-"
        token = Parser::Lexer.classify_short(current, 0, klass)
        if field = short_value_field(token)
          partial = token.inline_value || ""
          prefix = current[0, current.size - partial.size]
          return emit_value_candidates(request, field, partial, prefix, stdout)
        end
        return 0 if current.includes?('=')
      end

      emit_option_names(klass, stdout)
      0
    end

    private def short_value_field(token : Parser::Token) : FieldInfo?
      return unless field = token.binding.try(&.field)
      return if field.parameterless?
      return if token.short_chain.any?(&.action.try(&.early?))
      field if token.inline_value || has_value_candidates?(field)
    end

    private def emit_option_names(klass : Command.class, stdout : IO) : Nil
      klass.schema.visible_actions.each do |action|
        action.short.try { |short| emit_candidate(stdout, "-#{short}", action.description) }
        action.flag.try { |flag| emit_candidate(stdout, "--#{flag}", action.description) }
      end
      klass.schema.visible_options.each do |option|
        option.short.try &.each_char { |char| emit_candidate(stdout, "-#{char}", option.description) }
        emit_candidate(stdout, "--#{option.long}", option.description)
        option.aliases.each { |name| emit_candidate(stdout, "--#{name}", option.description) }
        option.negation.try { |neg| emit_candidate(stdout, "--#{neg}", "disable --#{option.long}") }
      end
    end

    private def has_value_candidates?(field : FieldInfo) : Bool
      return false if field.hidden?
      field.dynamic_completion? || (!field.hash? && !!field.choices.try(&.present?))
    end

    private def emit_value_candidates(request : Request, field : FieldInfo, partial : String, prefix : String, stdout : IO) : Int32
      return 0 if field.hidden?
      candidates = request.lexed.leaf.__faceplate_complete(field.name, partial, request.context) if field.dynamic_completion?
      candidates = field.choices unless field.hash? || candidates.try(&.present?)
      if candidates && !candidates.empty?
        candidates.each do |candidate|
          next if candidate.empty? || candidate.matches?(Text::CONTROL_RUN_RE)
          stdout.puts "#{prefix}#{candidate}"
        end
      elsif file_completion?(field, prefix)
        return FILE_COMPLETION_STATUS
      end
      0
    end

    private def file_completion?(field : FieldInfo, prefix : String) : Bool
      return false unless field.path?
      return false if field.hash? || field.dynamic_completion?
      prefix.empty? || prefix.ends_with?('=')
    end

    private def emit_candidate(stdout : IO, name : String, description : String?) : Nil
      return if name.matches?(Text::CONTROL_RUN_RE)
      stdout << name
      stdout << '\t' << Text.flatten_controls(description).strip if description && !description.empty?
      stdout << '\n'
    end

    private def emit_subcommand_names(klass : Command.class, stdout : IO) : Nil
      klass.schema.each_subcommand do |sub|
        emit_candidate(stdout, sub.canonical, sub.description)
        sub.aliases.each { |name| emit_candidate(stdout, name, sub.description) }
      end
    end
  end
end
