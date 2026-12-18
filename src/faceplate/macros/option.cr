require "../command"

module Faceplate
  abstract class Command
    RESERVED_FIELD_NAMES = %w[
      stdin stdout stderr
      call itself dup clone tap to_s inspect hash object_id
      check_required check_groups check_flag_constraints
      initialize finalize
    ]

    RESERVED_PREDICATE_NAMES = %w[is_a responds_to nil]

    private UNSAFE_VALUE_NAME = /["\\]|\#\{/

    private def self.__faceplate_value_name(value : ::String, field : ::String) : ::String
      raise ::ArgumentError.new("`value_name:` on #{field} is empty") if value.empty?
      raise ::ArgumentError.new("`value_name:` on #{field} contains control characters") if value.matches?(::Faceplate::CONTROL_CHARS_PATTERN)
      raise ::ArgumentError.new("`value_name:` on #{field} contains a quote, backslash or interpolation marker") if value.matches?(UNSAFE_VALUE_NAME)
      value
    end

    macro option(__fp_decl, **opts, &block)
      __faceplate_field(:option, {{ __fp_decl }}, {{ opts.double_splat }}) {{ block }}
    end

    macro argument(__fp_decl, **opts, &block)
      __faceplate_field(:argument, {{ __fp_decl }}, {{ opts.double_splat }}) {{ block }}
    end

    macro flag(__fp_name, **opts, &block)
      {%
        raise "flag expects a bare name (no type), got `#{__fp_name}`. Use `option #{__fp_name}` for non-Bool fields." if __fp_name.is_a?(TypeDeclaration)
        unless (__fp_name.is_a?(Call) || __fp_name.is_a?(Var)) && __fp_name.id.stringify =~ /\A[a-z][a-z0-9_]*\z/
          raise "flag expects a snake_case identifier (e.g. `flag verbose`); got `#{__fp_name}`"
        end
      %}
      __faceplate_field(:option, {{ __fp_name.id }} : Bool = false, {{ opts.double_splat }}) {{ block }}
    end

    private macro __faceplate_register_flags(name, short, long, aliases, negation)
      {%
        unless short.nil? || short.is_a?(StringLiteral)
          raise "`short:` must be a String literal on `#{name.id}`"
        end
        if short
          raise "`short:` on `#{name.id}` is empty" if short.empty?
          raise "`short:` value #{short} on `#{name.id}` contains characters outside the safe set [A-Za-z0-9?]. Pass bare characters without a leading `-`." unless short =~ /\A[A-Za-z0-9?]+\z/
          raise "duplicate character in `short: #{short}` on `#{name.id}`" if short.chars.uniq.size != short.size
        end

        raise "`long:` must be a String literal on `#{name.id}`" unless long.nil? || long.is_a?(StringLiteral)
        raise "`aliases:` must be an Array literal of String literals on `#{name.id}`" unless aliases.nil? || aliases.is_a?(ArrayLiteral)
        raise "`negation:` expects a String literal on `#{name.id}`" unless negation.nil? || negation.is_a?(StringLiteral)
        canonical = long || name.tr("_", "-")
        if !long && (canonical.includes?("--") || canonical.ends_with?("-"))
          raise "option `#{name.id}` derives the long name `--#{canonical.id}` with a doubled or trailing dash. Rename the field or pass an explicit `long:`."
        end
        longs = {} of ::String => ::String
        {long: [canonical], alias: aliases, negation: negation ? [negation] : nil}.each do |kind, flags|
          if flags
            label = kind == "alias" ? "`aliases:` entry" : "`#{kind}:` value"
            flags.each do |flag|
              raise "#{label.id} on `#{name.id}` must be a String literal" unless flag.is_a?(StringLiteral)
              raise "#{label.id} on `#{name.id}` is empty" if flag.empty?
              raise "#{label.id} #{flag} on `#{name.id}` must match [A-Za-z0-9._][A-Za-z0-9._-]*" unless flag =~ ::Faceplate::SAFE_NAME
              raise "duplicate long name `--#{flag.id}` on `#{name.id}`: the canonical long, aliases and negation must be distinct." if longs.has_key?(flag)
              longs[flag] = kind.stringify
            end
          end
        end
      %}
      {% if short %}
        {% for ch in short.chars %}
          __faceplate_claim_short({{ ch.id.stringify }}, {{ name }}, false)
        {% end %}
      {% end %}
      {% for flag, kind in longs %}
        __faceplate_claim_long({{ flag }}, {{ name }}, {{ kind }}, false)
      {% end %}
    end

    private macro __faceplate_parse_hash_part(raw, type, choices, label)
      begin
        ::Faceplate::Types.parse({{ raw }}, {{ type }})
      rescue ex : ::ArgumentError | ::TypeCastError | ::OverflowError | ::Time::Format::Error | ::URI::Error | ::Faceplate::ParseError
        {% hint = choices ? " (expected one of: #{choices.join(", ").id})" : "" %}
        raise ::Faceplate::ParseError.new({{ label }} + ": #{ex.message}{{ hint.id }}")
      end
    end

    private macro __faceplate_field(__fp_kind, __fp_decl, **opts, &block)
      {%
        raise "#{__fp_kind.id} expects `name : Type [= default]`, got #{__fp_decl.class_name}" unless __fp_decl.is_a?(TypeDeclaration)
        field_name = __fp_decl.var.id
        name = field_name.stringify
        field_type = __fp_decl.type
        field_default = __fp_decl.value
        has_default = !field_default.is_a?(Nop)
        is_option = __fp_kind == :option
        noun = is_option ? "field" : "argument"
        ref = "#{noun.id} `#{field_name}`"

        raise "field name `#{field_name}` starts with an underscore. Pick a name without a leading underscore." if name.starts_with?("_")
        raise "field name `#{field_name}` is not a valid Crystal snake_case identifier" unless name =~ /\A[a-z][a-z0-9_]*\z/
        raise "field name `#{field_name}` is a Crystal pseudo-method and is disallowed for every field kind." if ::Faceplate::Command::RESERVED_PREDICATE_NAMES.includes?(name)
        raise "field name `#{field_name}` collides with a Faceplate::Command method. Use a different field name and customize `long:` or `value_name:` instead." if ::Faceplate::Command::RESERVED_FIELD_NAMES.includes?(name)
        raise "field name `#{field_name}` ends with `__source`: that suffix is reserved for the framework's per-field source tracker." if name.ends_with?("__source")
        raise "field `#{field_name}` is already declared in `#{@type}`: option/argument names must be unique" if FACEPLATE_FIELD_NAMES.includes?(name)
        if ancestor = @type.ancestors.find { |owner| owner < ::Faceplate::Command && owner.constant("FACEPLATE_FIELD_NAMES").includes?(name) }
          raise "field `#{field_name}` is already declared on ancestor `#{ancestor}`: inherited fields can't be redeclared."
        end
        FACEPLATE_FIELD_NAMES << name

        allowed = %w[description value_name default_desc hidden]
        allowed += is_option ? %w[short long aliases env env_split negation accumulate requires] : %w[passthrough]
        kwargs = opts.keys
        kwargs.each do |k|
          raise "unknown kwarg `#{k.id}:` on #{__fp_kind.id} `#{field_name}` (valid: #{allowed.join(", ").id})" unless allowed.includes?(k.stringify)
        end
        if block
          raise "field block for `#{field_name}` takes no arguments. Bind the value inside `validate` or `completion` instead." unless block.args.empty?
          body = block.body
          expressions = body.is_a?(Expressions) ? body.expressions : [body]
          expressions.reject { |e| e.is_a?(Nop) }.each do |expr|
            unless expr.is_a?(Call) && expr.receiver.is_a?(Nop)
              raise "#{__fp_kind.id} block for `#{field_name}` contains an unsupported expression `#{expr}`. Use a flat list of setter calls."
            end
            setter = expr.name.stringify
            raise "setter `#{setter.id}` on #{ref.id} takes no named arguments" if expr.named_args && !expr.named_args.empty?
            if setter == "validate" || setter == "completion"
              raise "`#{setter.id}` declared more than once in block for #{ref.id}" if opts.has_key?(setter)
              raise "`#{setter.id}` on #{ref.id} requires a block argument" if expr.block.is_a?(Nop)
              raise "`#{setter.id}` on #{ref.id} takes no positional arguments" unless expr.args.empty?
              if setter == "completion"
                raise "`completion` block for #{ref.id} expects at most 2 arguments (current, context); got #{expr.block.args.size}" if expr.block.args.size > 2
              elsif expr.block.args.size > 1
                raise "`validate` block for #{ref.id} expects exactly 1 argument or an implicit binding; got #{expr.block.args.size}"
              end
              opts[setter] = expr.block
            else
              raise "setter `#{setter.id}` on #{ref.id} takes exactly one argument" unless expr.args.size == 1
              raise "setter `#{setter.id}` on #{ref.id} takes no block" unless expr.block.is_a?(Nop) && expr.block_arg.is_a?(Nop)
              raise "unknown #{__fp_kind.id} setter `#{setter.id}` in block for `#{field_name}`" unless allowed.includes?(setter)
              raise "`#{setter.id}` is set both as a kwarg and in the block for `#{field_name}`" if kwargs.includes?(expr.name)
              raise "`#{setter.id}` set more than once in the block for `#{field_name}`" if opts.has_key?(setter)
              opts[setter] = expr.args.first
            end
          end
        end

        resolved = field_type.resolve
        arms = resolved.union_types.reject { |arm| arm == ::Nil }
        raise "#{ref.id} can't be typed `Nil`: there's no value to parse." if arms.empty?
        raise "#{ref.id} has a multi-arm union type `#{resolved}`: only `T?` (single non-nil arm) is supported." if arms.size > 1
        base = arms.first
        container = base.name(generic_args: false)
        is_array = container == "Array"
        is_hash = container == "Hash"
        multi = is_array || is_hash
        is_required = !has_default && !resolved.nilable? && !multi
        is_switch = is_option && resolved == ::Bool
        passthrough = opts.has_key?(:passthrough) ? opts[:passthrough] : false
        if opts.has_key?(:passthrough)
          raise "`passthrough:` on #{ref.id} expects a Bool literal (`true` or `false`)" unless passthrough.is_a?(BoolLiteral)
          raise "`passthrough:` requires a scalar or a final `Array(String)` argument; got `#{field_type}` on `#{field_name}`" if multi && resolved != ::Array(::String)
          FACEPLATE_PASSTHROUGH << name if passthrough
        end
        raise "Hash positional arguments are not supported; use Array(T) for variadic positionals" if !is_option && is_hash
        if multi && resolved.nilable?
          empty = is_array ? "[] of #{base.type_vars.first}" : "{} of #{base.type_vars.first} => #{base.type_vars.last}"
          raise "nilable #{container} #{is_option ? "option".id : "positional".id} `#{field_name}` is not supported. Use `#{base} = #{empty.id}` instead"
        end

        targets = multi ? base.type_vars : [base]
        int_types = %w[Int8 Int16 Int32 Int64 UInt8 UInt16 UInt32 UInt64]
        builtin_types = int_types + %w[Float32 Float64 Bool String Path URI Time Time::Span]
        targets.each_with_index do |target, index|
          if multi
            raise "#{ref.id} needs a concrete #{container} type" unless target.is_a?(TypeNode)
            part = is_array ? "element" : (index == 0 ? "key" : "value")
            raise "#{ref.id} has #{part.id} type `#{target}`: #{container} #{part.id}s must be a single non-nilable type" if target.nilable? || target.union?
            nested = target.name(generic_args: false)
            raise "#{ref.id} has a nested-container #{part.id} type `#{target}`. Use a scalar or `Parsable` type." if nested == "Array" || nested == "Hash"
          end
          unless target < ::Enum || target < ::Faceplate::Parsable || builtin_types.includes?(target.stringify)
            raise "#{ref.id} has an unsupported parse type `#{target}`. Use a built-in scalar, an enum or a type that includes `Faceplate::Parsable` with `def self.parse(raw : String) : self`."
          end
        end
        flags = targets.select { |target| target < ::Enum && target.annotation(::Flags) }
        unless flags.empty?
          raise "#{ref.id} uses the `@[Flags]` enum `#{flags.map(&.stringify).join("` and `").id}`, which faceplate doesn't support. Use a plain enum and `Array(#{flags.first})` to accept more than one member."
        end
        key_type = is_hash ? targets.first : nil
        parse_type = targets.last
        key_choices = (is_hash && key_type < ::Enum) ? key_type.constants.map(&.stringify.underscore) : nil
        enum_choices = (parse_type < ::Enum) ? parse_type.constants.map(&.stringify.underscore) : nil

        description = opts[:description]
        value_name = opts[:value_name]
        hidden = opts[:hidden] || false
        env = opts[:env]
        env_split = opts[:env_split]
        accumulate = opts[:accumulate] || false
        requires = opts[:requires]
        field_section = FACEPLATE_SECTION_STACK.last
        numeric_default = field_default.is_a?(NumberLiteral) ? field_default.stringify.gsub(/_?[iuf](8|16|32|64|128)$/, "") : nil

        raise "`description:` on #{ref.id} contains control characters (other than `\\n`)" if description.is_a?(StringLiteral) && description =~ /[\x00-\x09\x0b-\x1f\x7f]/
        raise "`hidden:` on #{ref.id} expects a Bool literal (`true` or `false`)" unless hidden.is_a?(BoolLiteral)
        if opts.has_key?(:value_name)
          raise "`value_name:` on #{ref.id} labels a switch or count flag, which takes no value" if is_switch || accumulate
          if value_name.is_a?(StringLiteral)
            raise "`value_name:` on #{ref.id} is empty" if value_name.empty?
            raise "`value_name:` on #{ref.id} contains control characters" if value_name =~ ::Faceplate::CONTROL_CHARS_PATTERN
            raise "`value_name:` on #{ref.id} contains a quote, backslash or interpolation marker" if value_name =~ ::Faceplate::Command.constant("UNSAFE_VALUE_NAME")
          elsif value_name.class_name.ends_with?("Literal")
            raise "`value_name:` on #{ref.id} expects a String expression"
          end
        end

        if active_group = FACEPLATE_GROUP_STACK.last
          group_name = active_group[:name]
          raise "#{ref.id} inside group `#{group_name.id}` must be optional (nilable or with a default)" if is_required
          if hidden
            marker = kwargs.includes?("hidden".id) ? "" : " (block-form)"
            raise "#{ref.id} is `hidden: true`#{marker.id} but belongs to group `#{group_name.id}`: hidden members produce contradictory diagnostics. Make it visible or move it out of the group."
          end
          active_group[:members] << name
        end

        if is_option
          unless env.nil?
            raise "`env:` on #{ref.id} expects a String literal" unless env.is_a?(StringLiteral)
            raise "`env:` on #{ref.id} is empty" if env.empty?
            raise "`env:` value #{env} on #{ref.id} is not a valid POSIX env-var identifier (must match `[A-Za-z_][A-Za-z0-9_]*`)" unless env =~ /\A[A-Za-z_][A-Za-z0-9_]*\z/
          end
          unless env_split.nil?
            raise "`env_split:` on #{ref.id} expects a String literal" unless env_split.is_a?(StringLiteral)
            raise "`env_split:` on #{ref.id} is empty. Pass a non-empty delimiter" if env_split.empty?
            raise "`env_split:` on #{ref.id} has no `env:` to split" unless env
            raise "`env_split:` on #{ref.id} requires an `Array(T)` or `Hash(K, V)` field" unless multi
          end
          raise "`hidden: true` on required #{ref.id} has no `env:` and no default: users can't see how to satisfy this field." if hidden && is_required && !env
          raise "`negation:` is only valid for Bool options (got `#{field_type}` on `#{field_name}`)" if opts[:negation] && !is_switch
          raise "Bool option `#{field_name}` needs an explicit default: `option #{field_name} : Bool = false` (or `= true`)." if is_switch && is_required
          raise "`accumulate:` on #{ref.id} expects a Bool literal (`true` or `false`)" unless accumulate.is_a?(BoolLiteral)
          if accumulate
            raise "`accumulate: true` requires an integer-typed field (Int8..Int64, UInt8..UInt64); got `#{field_type}` on `#{field_name}`." unless int_types.includes?(resolved.stringify)
            raise "accumulate option `#{field_name}` needs an explicit default: `option #{field_name} : #{field_type} = 0`." unless has_default
            raise "`#{field_name}` has `accumulate: true` with a default that isn't a literal `0`: a count flag resets to 0 on its first argv occurrence. Use `= 0` or drop `accumulate:`." unless numeric_default == "0"
          end
          unless requires.nil?
            requires = [requires] if requires.is_a?(StringLiteral)
            raise "`requires:` expects a String or Array(String) on #{ref.id}" unless requires.is_a?(ArrayLiteral)
            requires = requires.map do |required|
              raise "`requires:` entries must be String literals on #{ref.id}" unless required.is_a?(StringLiteral)
              raise "#{ref.id} cannot require itself" if required == name
              required
            end
            requires = nil if requires.empty?
          end
        else
          raise "#{ref.id} is declared inside `option_section #{field_section}`: `option_section` groups options, not positional arguments." if field_section
          chain = ([@type] + @type.ancestors).select { |a| a < ::Faceplate::Command }
          raise "#{ref.id} follows a variadic Array(T) argument; the variadic must be last" if chain.any? { |a| !a.constant("FACEPLATE_VARIADIC_ARG_DECLARED").empty? }
          raise "required #{ref.id} follows an optional argument: required positionals must come first" if is_required && chain.any? { |a| !a.constant("FACEPLATE_OPTIONAL_ARG_DECLARED").empty? }
          raise "`hidden: true` on required #{ref.id} has no escape hatch. Give it a default, make it nilable or drop `hidden: true`." if hidden && is_required
          raise "visible #{ref.id} follows a hidden positional argument: hidden positionals must come after every visible positional." if !hidden && chain.any? { |a| !a.constant("FACEPLATE_HIDDEN_ARG_DECLARED").empty? }
          FACEPLATE_VARIADIC_ARG_DECLARED << true if is_array
          FACEPLATE_OPTIONAL_ARG_DECLARED << name unless is_required
          FACEPLATE_HIDDEN_ARG_DECLARED << name if hidden
        end

        default_desc = nil
        if opts.has_key?(:default_desc)
          display = opts[:default_desc]
          if display != false
            raise "`default_desc:` cannot describe a required #{ref.id} without a default" if is_required
            raise "`default_desc:` on #{ref.id} expects a String expression or `false`" if display.class_name.ends_with?("Literal") && !display.is_a?(StringLiteral)
            default_desc = display
          end
        elsif enum_choices && (field_default.is_a?(Path) || field_default.is_a?(SymbolLiteral))
          member = field_default.id.stringify.split("::").last.underscore
          default_desc = member if enum_choices.includes?(member)
        elsif field_default.is_a?(StringLiteral)
          default_desc = field_default
        elsif field_default.is_a?(BoolLiteral)
          default_desc = field_default.stringify if !is_switch || field_default
        elsif numeric_default && !accumulate
          default_desc = numeric_default
        end
        validator = opts[:validate]
        completion = opts[:completion]
        option_label = "`--#{(opts[:long] || name.tr("_", "-")).id}`" if accumulate
      %}

      {% if is_option %}
        __faceplate_register_flags({{ name }}, {{ opts[:short] }}, {{ opts[:long] }}, {{ opts[:aliases] }}, {{ opts[:negation] }})
      {% end %}

      def self.__faceplate_field_{{ field_name }} : ::Faceplate::FieldInfo
        ::Faceplate::FieldInfo.new(
          kind: {{ __fp_kind }},
          name: {{ name }},
          type_name: {{ field_type.stringify }},
          short: {{ opts[:short] }},
          long: {{ opts[:long] }},
          aliases: {{ opts[:aliases] }},
          env: {{ env }},
          env_split: {{ env_split }},
          description: ({{ description }}).presence,
          {% if value_name && !value_name.is_a?(StringLiteral) %}
            value_name: __faceplate_value_name({{ value_name }}, {{ ref }}),
          {% else %}
            value_name: {{ value_name }},
          {% end %}
          hidden: {{ hidden }},
          has_default: {{ has_default }},
          default_desc: {{ default_desc }},
          section: {{ field_section }},
          hash: {{ is_hash }},
          time: {{ targets.includes?(::Time) }},
          path: {{ targets.includes?(::Path) }},
          multi: {{ multi }},
          required: {{ is_required }},
          choices: {{ enum_choices }},
          key_choices: {{ key_choices }},
          dynamic_completion: {{ completion != nil }},
          passthrough: {{ passthrough }},
          {% if is_option %}
            switch: {{ is_switch }},
            negation: {{ opts[:negation] }},
            accumulate: {{ accumulate }},
            requires: {{ requires }},
            builtin_kind: {{ FACEPLATE_BUILTIN_FIELD_KINDS[name] }},
          {% end %}
        )
      end

      @[::Faceplate::Field(
        kind: {{ __fp_kind }},
        name: {{ name }},
        hidden: {{ hidden }},
        multi: {{ multi }},
        required: {{ is_required }},
        dynamic_completion: {{ completion != nil }},
        switch: {{ is_switch }},
        accumulate: {{ accumulate }},
        requires: {{ requires }},
      )]
      {% if is_required %}
        @{{ field_name }} : ({{ field_type }})? = nil
      {% elsif has_default %}
        @{{ field_name }} : {{ field_type }} = {{ field_default }}
      {% elsif multi %}
        @{{ field_name }} : {{ field_type }} = {{ base }}.new
      {% else %}
        @{{ field_name }} : {{ field_type }} = nil
      {% end %}
      @{{ field_name }}__source : ::Faceplate::Source = ::Faceplate::Source::Default

      @[::Faceplate::FieldGetter]
      def {{ field_name }} : {{ field_type }}
        value = @{{ field_name }}
        {% if is_required %}
          if value.nil?
            if @__faceplate_populated
              __faceplate_missing(self.class.schema.find_by_name({{ name }}).not_nil!)
            end
            raise ::Faceplate::ParseError.new("required {{ __fp_kind.id }} #{label_for({{ name }})} was read before argv/env population completed. Read it in `call` or a `before` hook, not in `initialize`")
          end
        {% end %}
        value
      end

      {% if is_switch %}
        @[::Faceplate::FieldGetter]
        def {{ field_name }}? : ::Bool
          @{{ field_name }}
        end
      {% end %}

      def __faceplate_set_{{ field_name }}(raw : ::String, source : ::Faceplate::Source) : ::Nil
        {% if is_hash %}
          key_raw, sep, val_raw = raw.partition('=')
          raise ::Faceplate::ParseError.new("expected `key=value`, got #{raw.inspect}") if sep.empty?
          raise ::Faceplate::ParseError.new("empty key in #{raw.inspect}: expected `key=value` with a non-empty key") if key_raw.empty?
          parsed_key = __faceplate_parse_hash_part(key_raw, {{ key_type }}, {{ key_choices }}, "invalid key #{key_raw.inspect}")
          parsed = __faceplate_parse_hash_part(val_raw, {{ parse_type }}, {{ enum_choices }}, "invalid value for key #{key_raw.inspect}: #{val_raw.inspect}")
        {% else %}
          parsed = ::Faceplate::Types.parse(raw, {{ parse_type }})
        {% end %}
        {% if multi %}
          @{{ field_name }} = {{ base }}.new if @{{ field_name }}__source != source
        {% end %}
        {% if is_hash %}
          @{{ field_name }}[parsed_key] = parsed
        {% elsif is_array %}
          @{{ field_name }} << parsed
        {% else %}
          @{{ field_name }} = parsed
        {% end %}
        @{{ field_name }}__source = source
      end

      {% if accumulate %}
        def __faceplate_increment_{{ field_name }}(source : ::Faceplate::Source, label : ::String? = nil) : ::Nil
          if source.argv? && !@{{ field_name }}__source.argv?
            @{{ field_name }} = {{ parse_type }}.new(0)
          end
          begin
            @{{ field_name }} += 1
          rescue ::OverflowError
            raise ::Faceplate::ParseError.new("#{label || {{ option_label }}} exceeded the maximum value for {{ parse_type }}")
          end
          @{{ field_name }}__source = source
        end
      {% end %}

      {% if validator %}
        {%
          FACEPLATE_VALIDATORS << name
          FACEPLATE_ZEROARG_VALIDATORS << name if validator.args.empty?
          value_arg = validator.args.empty? ? "value".id : validator.args.first.id
          prefix = is_option ? "" : "argument "
        %}
        def __faceplate_validate_{{ field_name }} : ::Nil
          {{ value_arg }} = self.{{ field_name }}
          %result = ->() : ::Bool | ::String | ::Nil { {{ validator.body }} }.call
          return if %result.nil? || %result == true
          %label = {{ prefix }} + label_for({{ name }})
          if %result.is_a?(::String)
            raise ::Faceplate::ParseError.new("#{%label}: #{%result}")
          end
          raise ::Faceplate::ParseError.new("validation failed for #{%label}")
        end
      {% end %}
      {% if completion %}
        completion_protocol

        {% partial = completion.args.empty? ? "current".id : completion.args.first.id %}
        def self.__faceplate_complete_{{ field_name }}(current %partial : ::String, ctx %context : ::Faceplate::CompletionContext) : ::Array(::String)
          {% unless partial == "_" %}
            {{ partial }} = %partial
          {% end %}
          {% if completion.args.size == 2 && completion.args.last.id != "_" %}
            {{ completion.args.last.id }} = %context
          {% end %}
          {{ completion.body }}
        end
      {% end %}
    end
  end
end
