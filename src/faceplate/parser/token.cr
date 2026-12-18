require "../schema"

module Faceplate::Parser
  struct Token
    getter kind : Kind
    getter argv_index : Int32
    getter raw : String
    getter name : String?
    getter binding : Binding?
    getter short_chain : Array(Binding)
    getter unknown_short : Char?
    getter verb_klass : (Command.class)?
    getter inline_value : String?

    EMPTY_CHAIN = [] of Binding

    def initialize(
      @kind : Kind,
      @argv_index : Int32,
      @raw : String,
      @name : String? = nil,
      @binding : Binding? = nil,
      @short_chain : Array(Binding) = EMPTY_CHAIN,
      @verb_klass : (Command.class)? = nil,
      @inline_value : String? = nil,
      @unknown_short : Char? = nil,
    )
    end

    def malformed_cluster? : Bool
      return false unless kind.short?
      return true if unknown_short
      !inline_value.nil? && !binding.try(&.takes_value?)
    end

    enum Kind
      Terminator
      Verb
      Long
      Short
      Value
      Positional
    end

    record Binding,
      owner : Command.class,
      name : String | Char,
      field : FieldInfo? = nil,
      action : ActionInfo? = nil do
      def self.resolve(owner : Command.class, name : String | Char) : self?
        schema = owner.schema
        if name.is_a?(Char)
          field = schema.find_by_short(name)
          action = schema.find_action_by_short(name) unless field
        else
          field = schema.find_by_long(name) || schema.find_by_negation(name)
          action = schema.find_action_by_flag(name) unless field
        end
        new(owner, name, field, action) if field || action
      end

      def flag : String
        name.is_a?(Char) ? "-#{name}" : "--#{name}"
      end

      def takes_value? : Bool
        return false unless option = field
        !option.parameterless?
      end

      def check_inline_value(value : String?) : Nil
        return unless value
        if action
          raise ParseError.new("action flag `#{flag}` takes no value; drop the `=value`")
        end
        option = field || raise InternalError.new("binding for #{flag} has no field or action")
        if option.accumulate?
          hint = option.count_hint(name.as?(String) || option.long, name.as?(Char))
          raise ParseError.new("`#{flag}` is a count flag and takes no value. Use bare `#{flag}` (repeat for higher counts: `#{hint}`).")
        end
        if name.is_a?(Char) && option.switch?
          raise ParseError.new("option `#{flag}` takes no value (unexpected `=` in `#{flag}=`)")
        end
      end

      def compatible?(other : Binding) : Bool
        field.try(&.parameterless?) == other.field.try(&.parameterless?) &&
          field.try(&.accumulate?) == other.field.try(&.accumulate?)
      end
    end
  end
end
