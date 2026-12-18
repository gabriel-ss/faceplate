require "../sources/source"
require "./artifacts"
require "./dispatcher"

module Faceplate::Parser
  class Matcher
    getter positionals_seen : Int32 = 0
    getter first_positional : String?
    getter pending_actions = [] of ActionInfo
    getter(artifacts : Artifacts) { Artifacts.new }
    private getter(arguments : Array(FieldInfo)) { @dispatch.leaf.schema.arguments }
    @arg_index = 0

    def initialize(@instance : Command?, @dispatch : DispatchResult)
    end

    def match : Nil
      @dispatch.tokens.each_with_index do |token, i|
        case token.kind
        in .verb?, .terminator?, .value?
          next
        in .positional?
          consume_positional(token.raw)
        in .short?, .long?
          validate_only = @instance && token.malformed_cluster?
          @dispatch.each_option(token) do |binding, value|
            binding.check_inline_value(value)
            next if validate_only
            if action = binding.action
              @pending_actions << action if action.early? == @instance.nil?
            else
              apply_option(binding, value, i)
            end
          end
        end
      end
    end

    private def apply_option(binding : Token::Binding, value : String?, index : Int32) : Nil
      field = binding.field || raise InternalError.new("binding for #{binding.flag} has no field or action")
      if binding.takes_value? && !value
        following = @dispatch.tokens[index + 1]?
        raise ParseError.new("option `#{binding.flag}` requires a value") unless following && following.kind.value?
        value = following.raw
      end

      return unless @instance || field.builtin_kind
      label = "`#{binding.flag}`"
      raw = value || "true"
      if instance = @instance
        if field.accumulate?
          instance.__faceplate_increment(field.name, :argv, label)
        else
          raw = negate(raw, label) if field.negation == binding.name
          instance.__faceplate_set(field.name, raw, :argv, label)
        end
      else
        artifacts.set(field, raw, label)
      end
    end

    private def negate(value : String, label : String) : String
      (!Types.parse_bool(value)).to_s
    rescue ex : ParseError
      raise ParseError.new("#{label}: #{ex.message}")
    end

    private def consume_positional(raw : String) : Nil
      if instance = @instance
        unless field = arguments[@arg_index]?
          raise ParseError.new("unexpected positional argument: #{raw.inspect}")
        end
        instance.__faceplate_set(field.name, raw, :argv)
        @arg_index += 1 unless field.multi?
      else
        @first_positional ||= raw
        @positionals_seen += 1
      end
    end
  end
end
