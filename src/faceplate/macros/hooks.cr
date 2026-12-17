require "../command"

module Faceplate
  abstract class Command
    private macro __faceplate_define_simple_hook(kind, registry_name, &block)
      {%
        raise "`#{kind.id}` requires a block: `#{kind.id} { ... }`" unless block
        raise "`#{kind.id}` block takes no arguments (got #{block.args.size}: #{block.args.splat})" unless block.args.empty?
        registry = @type.constant(registry_name)
        tag = @type.name.gsub(/_/, "_u").gsub(/::/, "_c")
        method_name = "__faceplate_hook_#{kind.id}_#{tag}_#{registry.size}"
        registry << method_name
      %}

      def {{ method_name.id }} : Nil
        {{ block.body }}
      end
    end

    macro before(&block)
      __faceplate_define_simple_hook("before", "FACEPLATE_HOOKS_BEFORE") {{ block }}
    end

    macro after(&block)
      __faceplate_define_simple_hook("after", "FACEPLATE_HOOKS_AFTER") {{ block }}
    end

    macro on_error(&block)
      {%
        raise "`on_error` requires a block: `on_error { |err| ... }`" unless block
        raise "`on_error` block expects at most 1 argument (the Exception); got #{block.args.size}: #{block.args.splat}" if block.args.size > 1
        tag = @type.name.gsub(/_/, "_u").gsub(/::/, "_c")
        method_name = "__faceplate_hook_on_error_#{tag}_#{FACEPLATE_HOOKS_ON_ERROR.size}"
        FACEPLATE_HOOKS_ON_ERROR << method_name

        if block.args.empty?
          err_arg = "error".id
          FACEPLATE_ZEROARG_ON_ERROR << true
        else
          err_arg = block.args.first.id
          err_arg = "_error".id if err_arg == "_"
        end
      %}

      def {{ method_name.id }}({{ err_arg }} : Exception) : Nil
        {{ block.body }}
      end
    end
  end
end
