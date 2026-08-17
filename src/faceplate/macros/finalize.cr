require "../command"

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

    private macro __faceplate_precompute_merged
      {%
        root_first = [] of ::Object
        ([@type] + @type.ancestors).select { |a| a < ::Faceplate::Command }.each do |a|
          root_first.unshift(a)
          a.constant("FACEPLATE_HOOKS_AFTER").each { |h| FACEPLATE_MERGED_HOOKS_AFTER << h }
        end
        root_first.each do |a|
          a.constant("FACEPLATE_VALIDATORS").each { |v| FACEPLATE_MERGED_VALIDATORS << v }
          a.constant("FACEPLATE_ACTIONS").each { |entry| FACEPLATE_MERGED_ACTION_NAMES << entry[:name] unless entry[:early] }
          a.constant("FACEPLATE_HOOKS_BEFORE").each { |h| FACEPLATE_MERGED_HOOKS_BEFORE << h }
          a.constant("FACEPLATE_HOOKS_ON_ERROR").each { |h| FACEPLATE_MERGED_HOOKS_ON_ERROR << h }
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
          methods.each { |m| calls << m if m.name == "call" && !m.accepts_block? }
          initializers = methods.select { |m| m.name == "initialize" } if initializers.empty?
        end
        {call: calls, initialize: initializers}.each do |name, overloads|
          callable = overloads.any? do |m|
            splat = m.splat_index && m.args[m.splat_index]
            !m.accepts_block? && m.args.all? { |arg| arg == splat || !arg.default_value.is_a?(Nop) }
          end
          has_own_call = callable if name == "call"
          if !@type.abstract? && !overloads.empty? && !callable
            raise "`#{@type}##{name}` must be callable with zero arguments. Make all arguments optional or add a zero-argument overload."
          end
        end

        class_methods = @type.class.methods
        %w[format_help format_header].each do |name|
          overrides = class_methods.select { |m| m.name == name }
          callable = overrides.any? do |m|
            idx = m.splat_index
            idx ? idx >= 3 || m.args[idx].name != "" : m.args.size >= 3
          end
          if !overrides.empty? && !callable
            raise "`#{@type}.#{name.id}` doesn't accept three arguments and is silently ignored on `--help`. Use `def self.#{name.id}(schema, path, version = nil)`."
          end
        end

        unless @type.abstract? || has_own_call
          commands = chain.select { |a| a < ::Faceplate::Command }
          if commands.any? { |a| !a.constant("FACEPLATE_SUBCOMMANDS").empty? }
            fields = commands.reduce([] of ::String) do |names, a|
              names + (a.constant("FACEPLATE_FIELD_NAMES") - a.constant("FACEPLATE_BUILTIN_FIELD_KINDS").keys)
            end
            unreachable = fields + FACEPLATE_MERGED_ACTION_NAMES
            unless unreachable.empty?
              raise "`#{@type}` is a pure router and cannot process #{unreachable.join(", ").id}. Add `def call`, move them into subcommands, or use an abstract shared base whose concrete subclasses define `call`."
            end
          end
        end
      %}
      def self.__faceplate_has_own_call? : Bool
        {{ has_own_call }}
      end
    end
  end
end
