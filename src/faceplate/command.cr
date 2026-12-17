require "./annotations"
require "./errors"
require "./names"
require "./parsable"
require "./schema"
require "./sources/source"
require "./text"
require "./types"

module Faceplate
  abstract class Command
    @@_schema_cache : ::Faceplate::Schema? = nil

    FACEPLATE_MERGED_VALIDATORS     = [] of Nil
    FACEPLATE_MERGED_ACTION_NAMES   = [] of Nil
    FACEPLATE_MERGED_HOOKS_BEFORE   = [] of Nil
    FACEPLATE_MERGED_HOOKS_AFTER    = [] of Nil
    FACEPLATE_MERGED_HOOKS_ON_ERROR = [] of Nil

    macro inherited
      {% if !@type.type_vars.empty? %}
        {% raise "`#{@type}` can't be a generic Faceplate::Command subclass (type parameters: #{@type.type_vars.map(&.stringify).join(", ").id}). Generic command classes emit invalid code and crash the compiler; declare a concrete class instead." %}
      {% end %}

      FACEPLATE_GROUPS = {} of Nil => Nil
      FACEPLATE_GROUP_STACK    = [] of Nil
      FACEPLATE_SECTION_STACK  = [] of Nil
      FACEPLATE_SUBCOMMANDS    = [] of Nil
      FACEPLATE_PENDING_SUBCOMMANDS = [] of Nil
      FACEPLATE_HOOKS_BEFORE   = [] of Nil
      FACEPLATE_HOOKS_AFTER    = [] of Nil
      FACEPLATE_HOOKS_ON_ERROR = [] of Nil
      FACEPLATE_ACTIONS = [] of Nil
      FACEPLATE_EXAMPLES = [] of Nil
      FACEPLATE_CLAIMED_LONGS  = {} of Nil => Nil
      FACEPLATE_CLAIMED_SHORTS = {} of Nil => Nil
      FACEPLATE_VARIADIC_ARG_DECLARED = [] of Nil
      FACEPLATE_OPTIONAL_ARG_DECLARED = [] of Nil
      FACEPLATE_HIDDEN_ARG_DECLARED = [] of Nil
      FACEPLATE_FIELD_NAMES = [] of Nil
      FACEPLATE_VALIDATORS = [] of Nil
      FACEPLATE_ZEROARG_VALIDATORS = [] of Nil
      FACEPLATE_ZEROARG_ON_ERROR   = [] of Nil
      FACEPLATE_BUILTINS = {} of Nil => Nil
      FACEPLATE_BUILTINS_DISABLED = [] of Nil
      FACEPLATE_BUILTIN_FLAGS_EMITTED = [] of Nil
      FACEPLATE_BUILTIN_SUBS_EMITTED  = [] of Nil
      FACEPLATE_BUILTIN_FIELD_KINDS = {} of Nil => Nil

      FACEPLATE_MERGED_VALIDATORS     = [] of Nil
      FACEPLATE_MERGED_ACTION_NAMES   = [] of Nil
      FACEPLATE_MERGED_HOOKS_BEFORE   = [] of Nil
      FACEPLATE_MERGED_HOOKS_AFTER    = [] of Nil
      FACEPLATE_MERGED_HOOKS_ON_ERROR = [] of Nil

      macro finished
        __faceplate_check_zeroarg_shadowing
        __faceplate_emit_builtins
        __faceplate_source_queries
        __faceplate_precompute_merged
        __faceplate_finalize_subcommands
        __faceplate_finalize_call_shape
        __faceplate_check_disable_builtins_placement
      end
    end

    macro disable_builtins
      {% FACEPLATE_BUILTINS_DISABLED << true %}
    end

    def self.schema : ::Faceplate::Schema
      @@_schema_cache ||= begin
        computed = {% begin %}
          {%
            chain = [] of ::Object
            ([@type] + @type.ancestors).each { |a| chain.unshift(a) if a.class? && a < ::Faceplate::Command }
            claimed = {} of ::String => ::String
            subs = [] of ::Object
            groups = {} of ::String => ::Object
            sch_actions = [] of ::Object
            sch_examples = [] of ::Object
            action_owner = {} of ::String => ::String
            group_origin = {} of ::String => ::Object
            chain.each do |a|
              {short: "-", long: "--"}.each do |kind, prefix|
                a.constant("FACEPLATE_CLAIMED_#{kind.id.stringify.upcase.id}S").each do |name, owner|
                  flag = prefix + name
                  if existing = claimed[flag]
                    raise "#{kind.id} flag `#{flag.id}` is declared on both `#{existing.id}` and `#{owner[:ident].id}`"
                  end
                  claimed[flag] = owner[:ident]
                end
              end
              a.constant("FACEPLATE_ACTIONS").each do |entry|
                if existing = action_owner[entry[:name]]
                  raise "action `#{entry[:name].id}` is declared on both `#{existing.id}` and `#{a}`: each action name must bind to at most one body"
                end
                action_owner[entry[:name]] = a.stringify
                sch_actions << entry
              end
              a.constant("FACEPLATE_SUBCOMMANDS").each { |entry| subs << entry }
              a.constant("FACEPLATE_GROUPS").each do |k, v|
                raise "group `#{k.id}` is declared on both `#{group_origin[k]}` and `#{a}`" if group_origin[k]
                group_origin[k] = a
                groups[k] = v
              end
              a.constant("FACEPLATE_EXAMPLES").each { |entry| sch_examples << entry }
            end

            field_anns = @type.instance_vars.map { |iv| iv.annotation(::Faceplate::Field) }.select { |ann| ann }
            all_names = field_anns.map { |ann| ann[:name] }
            previous = nil
            field_anns.each do |ann|
              if ann[:kind] == :argument
                raise "command `#{@type}` declares both positional arguments and subcommands. Pick one." unless subs.empty?
                if previous
                  raise "argument `#{ann[:name].id}` declared AFTER variadic argument `#{previous[:name].id}`" if previous[:multi]
                  raise "REQUIRED argument `#{ann[:name].id}` follows optional argument `#{previous[:name].id}`" if ann[:required] && !previous[:required]
                  raise "VISIBLE argument `#{ann[:name].id}` follows hidden argument `#{previous[:name].id}`" if previous[:hidden] && !ann[:hidden]
                end
                previous = ann
              elsif ann[:requires]
                ann[:requires].each do |required|
                  raise "field `#{ann[:name].id}` requires unknown field `#{required}`. Declared fields: #{all_names}" unless all_names.includes?(required)
                end
              end
            end
          %}
          ::Faceplate::Schema.new(
            # Developer-authored prose and names go through verbatim — the `name` macro and the
            # literal checks in `macros/` already reject accidents at compile time, and anything
            # reaching here through a hand-written `self.faceplate_*` override is trusted code.
            command_name: faceplate_name,
            # `.presence` on every prose field is a rendering contract, not defanging: absent
            # prose must arrive as nil so each surface *skips* it. A blank string instead reaches
            # ~15 sinks that assume "present" — help rows ljust to trailing whitespace, man emits
            # `blank \-` in `.SH NAME` plus empty `.SH NOTES` and stray lines after `.TP`, docs
            # gets dangling `— ` items. It is blank-based (not just empty) to match whitespace-only
            # values, and it is applied here, at the single schema boundary, rather than at each sink.
            description: faceplate_description.presence,
            version: faceplate_version.presence,
            epilog: faceplate_epilog.presence,
            banner: faceplate_banner.presence,
            examples: [
              {% for e in sch_examples %}
                ::Faceplate::ExampleInfo.new({{ e[:command] }}, {{ e[:description] }}.presence),
              {% end %}
            ] of ::Faceplate::ExampleInfo,
            aliases: faceplate_aliases,
            fields: [
              {% for ann in field_anns %}
                ::Faceplate::FieldInfo.new(
                  {% for key, value in ann.named_args %}
                    {{ key.id }}: {{ value }}{% if key == "description" %}.presence{% end %},
                  {% end %}
                ),
              {% end %}
            ] of ::Faceplate::FieldInfo,
            subcommands: [
              {% for entry in subs %}
                ::Faceplate::SubcommandInfo.resolve(
                  {{ entry[:resolver].id }}, {{ entry[:explicit_name] }},
                  {% if entry[:explicit_aliases].empty? %}[] of ::String{% else %}{{ entry[:explicit_aliases] }}{% end %},
                  {{ entry[:group] }},
                ),
              {% end %}
            ] of ::Faceplate::SubcommandInfo,
            groups: [
              {% for name, group in groups %}
                ::Faceplate::GroupInfo.new(
                  {{ name }},
                  {{ group[:require] }},
                  [{{ group[:members].splat }}] of ::String,
                ),
              {% end %}
            ] of ::Faceplate::GroupInfo,
            actions: [
              {% for entry in sch_actions %}
                ::Faceplate::ActionInfo.new(
                  name:        {{ entry[:name] }},
                  flag:        {{ entry[:flag] }},
                  short:       {{ entry[:short] }},
                  description: {{ entry[:description] }}.presence,
                  hidden:      {{ entry[:hidden] || false }},
                  builtin:     {{ entry[:builtin] || false }},
                  {% if entry[:early] %}
                    early_handler: ->self.__faceplate_early_{{ entry[:name].id }}(::Faceplate::ActionContext),
                  {% end %}
                ),
              {% end %}
            ] of ::Faceplate::ActionInfo,
            has_own_call: __faceplate_has_own_call?,
          )
        {% end %}
        seen_subnames = {} of ::String => ::String
        computed.each_subcommand do |info|
          info.aliases.unshift(info.canonical).each do |name|
            if existing = seen_subnames[name]?
              raise ::Faceplate::InternalError.new(
                "subcommand name collision on `#{{{ @type.stringify }}}`: `#{name}` is claimed by both `#{existing}` and `#{info.klass}`. A child class reopened with `name #{name.inspect}` / `aliases #{name.inspect}` AFTER registration produces this; declare the rename BEFORE the parent's `subcommand` line, or use the parent-side `as:` / `aliases:` overrides instead."
              )
            end
            seen_subnames[name] = info.klass.to_s
          end
        end
        computed
      end
    end

    def check_required : Nil
      self.class.schema.each_field do |field|
        __faceplate_missing(field) if field.required? && !provided?(field.name)
      end
    end

    private def __faceplate_missing(field : ::Faceplate::FieldInfo) : NoReturn
      kind = field.argument? ? "argument" : "option"
      message = "missing required #{kind} #{label_for(field.name)}"
      message += " (or set $#{field.env})" if field.env
      raise ::Faceplate::ParseError.new(message)
    end

    def check_flag_constraints : Nil
      self.class.schema.each_field do |field|
        field.each_requirement do |required|
          next unless __faceplate_field_set?(field.name) && !__faceplate_field_set?(required)
          raise ::Faceplate::ParseError.new("option #{label_for(field.name)} requires #{label_for(required)}")
        end
      end
    end

    def check_groups : Nil
      schema = self.class.schema
      schema.each_group do |group|
        members = group.members
        selected = members.select { |name| __faceplate_field_set?(name) }
        rule = case group.require
               in .at_most_one?  then "allows at most one of" if selected.size > 1
               in .exactly_one?  then "requires exactly one of" unless selected.size == 1
               in .at_least_one? then "requires at least one of" if selected.empty?
               in .together?     then "requires all of" unless selected.empty? || selected.size == members.size
               end
        next unless rule
        labels = members.join(", ") { |name| schema.display_label_for(name) }
        labels += " together" if group.require.together?
        note = selected.empty? ? "none were set" : "set: #{selected.join(", ") { |name| schema.display_label_for(name) }}"
        raise ::Faceplate::ParseError.new("group `#{group.name}` #{rule} #{labels} (#{note})")
      end
    end

    # A switch counts only when true and a count flag only above zero; a default never counts.
    def __faceplate_field_set?(name : String) : Bool
      return false unless provided?(name)
      {% for ivar in @type.instance_vars %}
        {% field = ivar.annotation(::Faceplate::Field) %}
        {% if field && field[:switch] %}
          return @{{ ivar.name }} if name == {{ field[:name] }}
        {% elsif field && field[:accumulate] %}
          return @{{ ivar.name }} > 0 if name == {{ field[:name] }}
        {% end %}
      {% end %}
      true
    end

    def self.__faceplate_complete(field_name : String, current : String) : Array(String)
      {% for ivar in @type.instance_vars %}
        {% if (field = ivar.annotation(::Faceplate::Field)) && field[:dynamic_completion] %}
          return __faceplate_complete_{{ ivar.name }}(current) if field_name == {{ field[:name] }}
        {% end %}
      {% end %}
      [] of String
    end

    def self.resolve_subcommand(name : String) : (::Faceplate::Command.class)?
      schema.find_subcommand(name).try(&.klass)
    end

    def __faceplate_set(name : String, raw : String, source : ::Faceplate::Source, label : String? = nil) : Nil
      {% for ivar in @type.instance_vars %}
        {% if field = ivar.annotation(::Faceplate::Field) %}
          return __faceplate_set_{{ ivar.name }}(raw, source) if name == {{ field[:name] }}
        {% end %}
      {% end %}
      raise ::Faceplate::InternalError.new("internal: __faceplate_set called with unknown field #{name.inspect}")
    rescue ex : ::Faceplate::ParseError
      raise ::Faceplate::ParseError.new(
        "#{label || label_for(name)}: #{ex.message.try { |m| ::Faceplate::Text.flatten_controls(m) }}",
        suggestion: ex.suggestion,
      )
    rescue ex : ArgumentError | TypeCastError | OverflowError | ::Time::Format::Error | ::URI::Error
      field = self.class.schema.find_by_name(name)
      message = "invalid value for #{label || label_for(name)}: #{raw.inspect}"
      if field.try(&.time?)
        message += " (expected an RFC 3339 timestamp, e.g. `2006-01-02T15:04:05Z`)"
      elsif (choices = field.try(&.choices)) && !choices.empty?
        message += " (expected one of: #{choices.join(", ")})"
      elsif (m = ex.message) && !m.empty?
        message += " (#{::Faceplate::Text.flatten_controls(m)})"
      end
      raise ::Faceplate::ParseError.new(message)
    end

    private def label_for(name : String) : String
      "`#{self.class.schema.display_label_for(name)}`"
    end

    def provided?(name : String) : Bool
      !source_of(name).default?
    end

    def source_of(name : String) : ::Faceplate::Source
      {% for ivar in @type.instance_vars %}
        {% if field = ivar.annotation(::Faceplate::Field) %}
          return @{{ ivar.name }}__source if name == {{ field[:name] }}
        {% end %}
      {% end %}
      raise ::ArgumentError.new("unknown field #{name.inspect} on #{self.class}")
    end

    def __faceplate_increment(name : String, source : ::Faceplate::Source, label : String? = nil) : Nil
      {% for ivar in @type.instance_vars %}
        {% if (field = ivar.annotation(::Faceplate::Field)) && field[:accumulate] %}
          return __faceplate_increment_{{ ivar.name }}(source, label) if name == {{ field[:name] }}
        {% end %}
      {% end %}
      raise ::Faceplate::InternalError.new("internal: `#{name}` is not a count-flag field")
    end

    def self.faceplate_name : String
      ::Faceplate::Names.canonical(name)
    end

    {% for property in %w[description version epilog banner] %}
      def self.faceplate_{{ property.id }} : String?
        nil
      end
    {% end %}

    def self.faceplate_aliases : Array(String)
      [] of String
    end

    def __faceplate_fire_action(name : String) : Nil
      {% for action in @type.constant("FACEPLATE_MERGED_ACTION_NAMES") %}
        return __faceplate_action_{{ action.id }} if name == {{ action }}
      {% end %}
    end

    def __faceplate_run_validators : Nil
      {% for name in @type.constant("FACEPLATE_MERGED_VALIDATORS") %}
        __faceplate_validate_{{ name.id }}
      {% end %}
    end

    def __faceplate_run_before_hooks : Nil
      {% for hook_name in @type.constant("FACEPLATE_MERGED_HOOKS_BEFORE") %}
        {{ hook_name.id }}
      {% end %}
    end

    def __faceplate_run_after_hooks(preserve_in_flight : Bool = false) : Nil
      latched_sentinel : ::Faceplate::Sentinel? = nil
      {% for hook_name in @type.constant("FACEPLATE_MERGED_HOOKS_AFTER") %}
        begin
          {{ hook_name.id }}
        rescue hook_err : ::Faceplate::Sentinel
          if preserve_in_flight || latched_sentinel
            __faceplate_warn("an after-hook raised #{hook_err.class.name} while an exit/error was already in progress; ignoring it so that is not masked")
          else
            latched_sentinel = hook_err
          end
        rescue hook_err
          __faceplate_warn("an after-hook raised: #{hook_err.message || hook_err.class.name}")
        end
      {% end %}
      raise latched_sentinel if latched_sentinel
    end

    def __faceplate_run_on_error_hooks(error : Exception) : Nil
      {% for hook_name in @type.constant("FACEPLATE_MERGED_HOOKS_ON_ERROR") %}
        begin
          {{ hook_name.id }}(error)
        rescue hook_err
          raise hook_err if hook_err.is_a?(::Faceplate::Sentinel)
          __faceplate_warn("an on_error hook raised: #{hook_err.message || hook_err.class.name}")
        end
      {% end %}
    end

    private def __faceplate_warn(message : String) : Nil
      stderr.puts "warning: #{::Faceplate::Text.flatten_controls(message)}"
    rescue ::IO::Error
    end

    @__faceplate_stdin : IO = STDIN
    @__faceplate_stdout : IO = STDOUT
    @__faceplate_stderr : IO = STDERR

    def stdin : IO
      @__faceplate_stdin
    end

    def stdout : IO
      @__faceplate_stdout
    end

    def stderr : IO
      @__faceplate_stderr
    end

    def __faceplate_inject_io(stdin : IO, stdout : IO, stderr : IO) : Nil
      @__faceplate_stdin = stdin
      @__faceplate_stdout = stdout
      @__faceplate_stderr = stderr
    end

    @__faceplate_populated : Bool = false

    def __faceplate_mark_populated : Nil
      @__faceplate_populated = true
    end

    def call : Int32?
      nil
    end
  end
end
