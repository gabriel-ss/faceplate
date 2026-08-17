require "../command"

module Faceplate
  abstract class Command
    macro group(name, require _require, &block)
      {%
        raise "`group` name must be a Symbol or String literal (got `#{name}` :: #{name.class_name}) — `group :auth, require: :exactly_one do ... end`" unless name.is_a?(SymbolLiteral) || name.is_a?(StringLiteral)
        group_name = name.id.stringify
        allowed = [:at_most_one, :exactly_one, :at_least_one, :together]
        raise "group `#{group_name.id}` require: must be one of #{allowed}, got `#{_require}`" unless allowed.includes?(_require)
        raise "`group` label is empty — pass a non-empty group name" if group_name.empty?
        raise "`group` name #{group_name} contains control characters — these break help section headings and parse-error messages" if group_name =~ ::Faceplate::CONTROL_CHARS_PATTERN
        raise "`group` name #{group_name} contains `\"` or `\\` — these break emitted Crystal error-message literals. Pick a name without quote / backslash characters." if group_name =~ /["\\]/
        raise "`group` name #{group_name} contains `\#{` — Crystal interpolation markers can't appear in the name; the emitted error-message literal would try to evaluate the interpolation against the runtime scope." if group_name =~ /\#\{/
        raise "`group #{group_name.id}` requires a block of field declarations: `group :#{group_name.id}, require: :exactly_one do ... end`" unless block
        raise "`group #{group_name.id}` block takes no arguments (got #{block.args.size}: #{block.args.splat})" unless block.args.empty?

        # Nesting is rejected here, so the open group is always the stack's last entry; the pop nils it.
        if active = FACEPLATE_GROUP_STACK.last
          raise "`group #{group_name.id}` is nested inside group `#{active[:name].id}` — nested constraint groups aren't supported. Declare each `group ... do ... end` as a sibling at the top level of the command body."
        end
        FACEPLATE_GROUP_STACK << {name: group_name, require: _require, members: [] of ::String}
      %}

      {{ block.body }}
      __faceplate_group_pop
    end

    # A separate call so it runs after the body's field declarations have registered as members.
    private macro __faceplate_group_pop
      {%
        entry = FACEPLATE_GROUP_STACK.last
        name = entry[:name]
        raise "group `#{name.id}` is declared more than once on this command — pick a different name or merge the blocks" if FACEPLATE_GROUPS[name]
        if ancestor = @type.ancestors.find { |a| a < ::Faceplate::Command && a.constant("FACEPLATE_GROUPS")[name] }
          raise "group `#{name.id}` is already declared on ancestor `#{ancestor}` — re-declaring on `#{@type}` would silently replace the parent's constraint. Rename the group or remove the parent's declaration."
        end
        raise "group `#{name.id}` with `require: #{entry[:require]}` is empty — no field declarations inside the block. The constraint can never be satisfied; either add option/argument/flag members, drop the group, or pick `:at_most_one` / `:together` (vacuously satisfied)." if entry[:members].empty? && [:exactly_one, :at_least_one].includes?(entry[:require])
        FACEPLATE_GROUPS[name] = {require: entry[:require], members: entry[:members]}
        FACEPLATE_GROUP_STACK[-1] = nil
      %}
    end
  end
end
