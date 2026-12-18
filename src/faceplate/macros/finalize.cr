require "../command"
require "./collisions"

module Faceplate
  abstract class Command
    private macro __faceplate_check_zeroarg_shadowing
      {%
        chain = ([@type] + @type.ancestors).select { |a| a < ::Faceplate::Command }
        field = FACEPLATE_ZEROARG_VALIDATORS.find { |name| name != "value" }
        if field && chain.any? { |a| a.constant("FACEPLATE_FIELD_NAMES").includes?("value") }
          raise "a field named `value` is declared; use `validate { |v| ... }` on `#{field.id}` to avoid shadowing its getter"
        end
        if !FACEPLATE_ZEROARG_ON_ERROR.empty? && chain.any? { |a| a.constant("FACEPLATE_FIELD_NAMES").includes?("error") }
          raise "a field named `error` is declared; use `on_error { |e| ... }` to avoid shadowing its getter"
        end
      %}
    end

    private macro __faceplate_emit_builtins
      {%
        ancestors = @type.ancestors.select { |a| a < ::Faceplate::Command }
        chain = [@type] + ancestors
        disabled = chain.any? { |a| !a.constant("FACEPLATE_BUILTINS_DISABLED").empty? }
        enabled = !disabled && !@type.abstract?
      %}
      {% for kind, info in ::Faceplate::Command::BUILTIN_KINDS %}
        {%
          owner = chain.find { |a| a.constant("FACEPLATE_BUILTINS")[kind.symbolize] }
          cfg = owner ? owner.constant("FACEPLATE_BUILTINS")[kind.symbolize] : info
          emit = enabled && (owner || info[:on])
          inherited = ancestors.any? { |a| a.constant("FACEPLATE_BUILTIN_FLAGS_EMITTED").includes?(kind) }
          if inherited && owner == @type && cfg[:flag_explicit]
            cfg[:flag].raise "`builtin_#{kind}` on `#{@type}` is too late: a concrete ancestor already emitted the `:#{kind}` builtin flag. Configure it on the ancestor or make that class abstract."
          end
          if disabled && owner && (cfg[:flag] || cfg[:subcommand])
            cfg[:site].raise "`builtin_#{kind}` on `#{@type}` is silently a no-op under `disable_builtins`. Use `flag: false` on individual builtins instead."
          end

          emit_sub = emit && cfg[:subcommand] && !ancestors.any? { |a| a.constant("FACEPLATE_BUILTIN_SUBS_EMITTED").includes?(kind) }
          emit_flag = emit && cfg[:flag] && !inherited
          if emit_flag
            name = info[:ivar]
            long = cfg[:flag].gsub(/^--/, "")
            short = cfg[:short] && cfg[:short].gsub(/^-/, "")
            action = kind == :help || kind == :version
            if action
              claimed = chain.any? do |a|
                claim = a.constant("FACEPLATE_CLAIMED_LONGS")[long]
                claim && claim[:ident] == name
              end
              user_action = !claimed && chain.any? do |a|
                a.constant("FACEPLATE_ACTIONS").any? { |entry| entry[:name] == name && !entry[:builtin] }
              end
              if user_action
                raise "`action :#{name.id}` collides with the auto-emitted `#{name.id}` builtin. Disable it with `builtin_#{kind} flag: false` or rename the action."
              end
            else
              claimed = chain.any? { |a| a.constant("FACEPLATE_FIELD_NAMES").includes?(name) }
            end
            if claimed && cfg[:flag_explicit]
              cfg[:flag].raise "`builtin_#{kind} flag: #{cfg[:flag]}` would be silently dropped because `#{name.id}` already claims this builtin."
            end
            emit_flag = !claimed
            if emit_flag && owner
              chain.each do |ancestor|
                if conflict = ancestor.constant("FACEPLATE_CLAIMED_LONGS")[long]
                  cfg[:site].raise "long flag `--#{long.id}` on `builtin_#{kind}` is already claimed by `#{conflict[:ident].id}`"
                end
                if short && (conflict = ancestor.constant("FACEPLATE_CLAIMED_SHORTS")[short])
                  cfg[:site].raise "short flag `-#{short.id}` on `builtin_#{kind}` is already claimed by `#{conflict[:ident].id}`"
                end
              end
            end
          end
        %}
        {% if emit_flag %}
          {% FACEPLATE_BUILTIN_FLAGS_EMITTED << kind %}
          {% if action %}
            action {{ kind.symbolize }}, flag: {{ long }}, short: {{ short }}, description: (__faceplate_{{ kind }}_description || {{ info[:description] }}), early: true do
              raise ::Faceplate::{{ kind == :help ? "ShowHelp".id : "ShowVersion".id }}.new
            end
          {% else %}
            {% FACEPLATE_BUILTIN_FIELD_KINDS[name] = kind.symbolize %}
            {% if kind == :completion %}
              option {{ name.id }} : String? = nil, long: {{ long }}, short: {{ short }}, value_name: "shell", description: (__faceplate_{{ kind }}_description || {{ info[:description] }}) do
                completion { |_partial| %w[bash zsh fish] }
              end
            {% else %}
              option {{ name.id }} : Bool = false, long: {{ long }}, short: {{ short }}, description: (__faceplate_{{ kind }}_description || {{ info[:description] }})
            {% end %}
          {% end %}
        {% end %}
        {% if emit_sub %}
          {% FACEPLATE_BUILTIN_SUBS_EMITTED << kind %}
          {% if kind == :completion %}
            completion_protocol
          {% end %}
          subcommand {{ info[:command].id }}, as: {{ cfg[:subcommand] }}
        {% end %}
      {% end %}
    end

    private macro __faceplate_source_queries
      {% unless FACEPLATE_FIELD_NAMES.empty? %}
        private enum FaceplateSourceField
          {% for name in FACEPLATE_FIELD_NAMES %}
            {{ name.capitalize.id }}
          {% end %}
        end

        def source_of(name : FaceplateSourceField) : ::Faceplate::Source
          case name
          {% for field in FACEPLATE_FIELD_NAMES %}
          in FaceplateSourceField::{{ field.capitalize.id }} then @{{ field.id }}__source
          {% end %}
          end
        end

        def provided?(name : FaceplateSourceField) : ::Bool
          !source_of(name).default?
        end
      {% end %}
    end

    private macro __faceplate_precompute_merged
      {%
        root_first = [] of ::Object
        ([@type] + @type.ancestors).select { |a| a < ::Faceplate::Command }.each do |a|
          root_first.unshift(a)
          a.constant("FACEPLATE_HOOKS_AFTER").each { |hook| FACEPLATE_MERGED_HOOKS_AFTER << hook }
        end
        boundary = nil
        root_first.each do |a|
          a.constant("FACEPLATE_PASSTHROUGH").each do |field|
            raise "argument `#{boundary.id}` already starts passthrough; remove `passthrough: true` from `#{field.id}`" if boundary
            boundary = field
          end
          a.constant("FACEPLATE_VALIDATORS").each { |v| FACEPLATE_MERGED_VALIDATORS << v }
          a.constant("FACEPLATE_ACTIONS").each { |entry| FACEPLATE_MERGED_ACTION_NAMES << entry[:name] unless entry[:early] }
          a.constant("FACEPLATE_HOOKS_BEFORE").each { |hook| FACEPLATE_MERGED_HOOKS_BEFORE << hook }
          a.constant("FACEPLATE_HOOKS_ON_ERROR").each { |hook| FACEPLATE_MERGED_HOOKS_ON_ERROR << hook }
        end
      %}
    end

    private macro __faceplate_finalize_call_shape
      {%
        chain = ([@type] + @type.ancestors).select { |a| a < ::Faceplate::Command || !a.class? }
        calls = [] of ::Object
        initializers = [] of ::Object
        chain.each do |a|
          methods = a.methods
          methods.each { |method| calls << method if method.name == "call" && !method.accepts_block? }
          initializers = methods.select { |method| method.name == "initialize" } if initializers.empty?
        end
        {call: calls, initialize: initializers}.each do |name, overloads|
          callable = overloads.any? do |method|
            splat = method.splat_index && method.args[method.splat_index]
            !method.accepts_block? && method.args.all? { |arg| arg == splat || !arg.default_value.is_a?(Nop) }
          end
          has_own_call = callable if name == "call"
          if !@type.abstract? && !overloads.empty? && !callable
            raise "`#{@type}##{name}` must be callable with zero arguments. Make all arguments optional or add a zero-argument overload."
          end
        end

        class_methods = @type.class.methods
        %w[format_help format_header].each do |name|
          overrides = class_methods.select { |method| method.name == name }
          callable = overrides.any? do |method|
            idx = method.splat_index
            idx ? idx >= 3 || method.args[idx].name != "" : method.args.size >= 3
          end
          if !overrides.empty? && !callable
            raise "`#{@type}.#{name.id}` doesn't accept three arguments and is silently ignored on `--help`. Use `def self.#{name.id}(schema, path, version = nil)`."
          end
        end

        unless @type.abstract? || has_own_call || FACEPLATE_MERGED_ACTION_NAMES.empty?
          if chain.any? { |a| a < ::Faceplate::Command && !a.constant("FACEPLATE_SUBCOMMANDS").empty? }
            raise "`#{@type}` is a pure router and cannot run regular actions. Use `early: true`, add `def call`, or put them on an abstract shared base whose concrete subclasses define `call`."
          end
        end
      %}
      def self.__faceplate_has_own_call? : Bool
        {{ has_own_call }}
      end
    end

    private macro __faceplate_check_disable_builtins_placement
      {%
        unless FACEPLATE_BUILTINS_DISABLED.empty?
          @type.ancestors.select { |a| a < ::Faceplate::Command }.each do |a|
            unless a.constant("FACEPLATE_BUILTIN_FLAGS_EMITTED").empty? && a.constant("FACEPLATE_BUILTIN_SUBS_EMITTED").empty?
              raise "`disable_builtins` on `#{@type}` is too late: `#{a}` already emitted builtins. Disable them on the base or make it abstract."
            end
          end
        end
      %}
    end

    private macro __faceplate_claim_long(long, new_ident, new_kind, new_is_action)
      {%
        if existing = FACEPLATE_CLAIMED_LONGS[long]
          new_desc = new_is_action ? "on action" : "as #{new_kind.id} on"
          old_desc = existing[:is_action] ? "on action" : "as #{existing[:kind].id} on"
          raise "long flag `--#{long.id}` is declared #{new_desc.id} `#{new_ident.id}` AND #{old_desc.id} `#{existing[:ident].id}`"
        end
        FACEPLATE_CLAIMED_LONGS[long] = {ident: new_ident, kind: new_kind, is_action: new_is_action}
      %}
    end

    private macro __faceplate_claim_short(char, new_ident, new_is_action)
      {%
        if existing = FACEPLATE_CLAIMED_SHORTS[char]
          unless new_is_action || existing[:is_action]
            raise "short flag `-#{char.id}` is declared on both `#{existing[:ident].id}` and `#{new_ident.id}`"
          end
          new_kind = new_is_action ? "action" : "option"
          old_kind = existing[:is_action] ? "action" : "option"
          raise "short flag `-#{char.id}` is declared on #{new_kind.id} `#{new_ident.id}` AND on #{old_kind.id} `#{existing[:ident].id}`"
        end
        FACEPLATE_CLAIMED_SHORTS[char] = {ident: new_ident, is_action: new_is_action}
      %}
    end
  end
end
