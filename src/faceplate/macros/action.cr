require "../command"

module Faceplate
  abstract class Command
    macro action(name, flag = nil, short = nil, description = nil, hidden = false, early = false, &block)
      {%
        raise "`action` expects a Symbol or String literal name (got `#{name}` :: #{name.class_name})" unless name.is_a?(SymbolLiteral) || name.is_a?(StringLiteral)
        action_name = name.id.stringify
        raise "`action :#{name.id}` requires a block: `action :#{name.id} do ... end`" unless block
        raise "`early:` on action `#{name.id}` expects `true` or `false`" unless early.is_a?(BoolLiteral)
        if early
          raise "early action `#{name.id}` accepts at most one context argument" if block.args.size > 1
        elsif !block.args.empty?
          raise "`action :#{name.id}` block takes no arguments. Use `early: true` for a class-level action with a context."
        end

        if active_section = FACEPLATE_SECTION_STACK.last
          raise "`action :#{name.id}` is declared inside `option_section #{active_section}` — `option_section` groups options, not action flags. Declare the action outside it."
        end
        if active_group = FACEPLATE_GROUP_STACK.last
          raise "`action :#{name.id}` is declared inside group `#{active_group[:name].id}` — a `group` constrains value-bearing options, not action flags. Declare the action outside it."
        end

        raise "`action` name `#{action_name.id}` is not a valid lowercase identifier (must match [a-z][a-z0-9_]*)" unless action_name =~ /\A[a-z][a-z0-9_]*\z/

        raise "`action :#{action_name.id}` needs at least one of `flag:` (long form) or `short:` (short form) — without either, the action can never fire." if flag.nil? && short.nil?

        if flag != nil
          raise "`flag:` on action `#{action_name.id}` expects a String literal (e.g. `flag: \"--help\"`); got `#{flag}` (#{flag.class_name})" unless flag.is_a?(StringLiteral)
          flag = flag.gsub(/^--/, "")
          raise "`flag:` on action `#{action_name.id}` is empty (after stripping leading `--`)" if flag.empty?
          raise "`flag:` value #{flag} on action `#{action_name.id}` contains characters outside the safe set [A-Za-z0-9._-]" unless flag =~ ::Faceplate::SAFE_NAME
        end

        if short != nil
          raise "`short:` on action `#{action_name.id}` expects a String literal" unless short.is_a?(StringLiteral)
          short = short.gsub(/^-/, "")
          raise "`short:` on action `#{action_name.id}` is empty (after stripping leading `-`)" if short.empty?
          raise "`short:` value #{short} on action `#{action_name.id}` must be a single bare character from [A-Za-z0-9?]" unless short =~ /\A[A-Za-z0-9?]\z/
        end

        raise "`description:` on action `#{action_name.id}` contains control characters (other than `\\n`) — these break help / docs / man rendering." if description.is_a?(StringLiteral) && description =~ /[\x00-\x09\x0b-\x1f\x7f]/
        raise "`hidden:` on action `#{action_name.id}` expects `true` or `false`; got `#{hidden}`" unless hidden == nil || hidden.is_a?(BoolLiteral)
      %}

      {% if flag %}
        __faceplate_claim_long({{ flag }}, {{ action_name }}, "action", true)
      {% end %}
      {% if short %}
        __faceplate_claim_short({{ short }}, {{ action_name }}, true)
      {% end %}

      {%
        ([@type] + @type.ancestors).each do |owner|
          if owner < ::Faceplate::Command && owner.constant("FACEPLATE_ACTIONS").any? { |entry| entry[:name] == action_name }
            raise "action `#{action_name.id}` is declared more than once on this class" if owner == @type
            raise "action `#{action_name.id}` is already declared on ancestor `#{owner}` — re-declaring on `#{@type}` would silently shadow the ancestor's body. Rename the action or remove the ancestor's declaration."
          end
        end

        builtin = FACEPLATE_BUILTIN_FLAGS_EMITTED.includes?(action_name.id)
        FACEPLATE_ACTIONS << {name: action_name, builtin: builtin, early: early}
      %}

      def self.__faceplate_action_info_{{ action_name.id }} : ::Faceplate::ActionInfo
        ::Faceplate::ActionInfo.new(
          name: {{ action_name }},
          flag: {{ flag }},
          short: {{ short }},
          description: ({{ description }}).presence,
          hidden: {{ hidden == true }},
          builtin: {{ builtin }},
          {% if early %}
            early_handler: ->self.__faceplate_early_{{ action_name.id }}(::Faceplate::ActionContext),
          {% end %}
        )
      end

      {% if early %}
        {% context = block.args.empty? || block.args.first.id == "_" ? "__faceplate_context".id : block.args.first.id %}
        def self.__faceplate_early_{{ action_name.id }}({{ context }} : ::Faceplate::ActionContext) : ::Nil
          {{ block.body }}
        end
      {% else %}
        def __faceplate_action_{{ action_name.id }} : ::Nil
          {{ block.body }}
        end
      {% end %}
    end
  end
end
