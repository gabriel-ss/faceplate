require "../command"

module Faceplate
  abstract class Command
    macro inherited
      FACEPLATE_DECLARED_METHODS = [] of Nil

      macro method_added(method)
        \{% FACEPLATE_DECLARED_METHODS << method unless method.name.starts_with?("_") %}
      end
    end

    private macro __faceplate_check_collisions
      {%
        owners = [@type] + (@type.ancestors - ::Faceplate::Command.ancestors)
        getters = {} of ::String => ::Object
        callable = {} of ::String => ::Object
        owners.each do |owner|
          methods = owner < ::Faceplate::Command ? owner.constant("FACEPLATE_DECLARED_METHODS") : owner.methods
          methods.each do |method|
            name = method.name.stringify
            if method.annotation(::Faceplate::FieldGetter)
              getters[name] = owner
            elsif !method.abstract? && !method.accepts_block?
              splat = method.splat_index && method.args[method.splat_index]
              if method.args.all? { |arg| arg == splat || !arg.default_value.is_a?(Nop) }
                callable[name] = {owner: owner, method: method} unless callable[name]
              end
            end
          end
        end
        getters.each do |name, owner|
          if conflict = callable[name]
            conflict[:method].raise "generated getter `#{owner}##{name.id}` collides with `#{conflict[:owner]}##{name.id}`, which is callable without arguments. Rename the field or the method."
          end
        end
      %}
    end
  end
end
