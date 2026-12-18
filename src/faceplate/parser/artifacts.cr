require "../schema"
require "../types"

module Faceplate::Parser
  class Artifacts
    @shell : String?
    @man = false
    @docs = false

    def set(field : FieldInfo, raw : String, label : String?) : Nil
      case field.builtin_kind
      when FieldInfo::BuiltinKind::Completion then @shell = raw
      when FieldInfo::BuiltinKind::Man        then @man = Types.parse_bool(raw)
      when FieldInfo::BuiltinKind::Docs       then @docs = Types.parse_bool(raw)
      end
    rescue err : ParseError
      raise ParseError.new("#{label}: #{err.message}")
    end

    def check(schema : Schema, positionals : Int32, first : String?) : Nil
      return unless @shell || @man || @docs
      check_positionals(positionals, first)
      schema.each_field do |field|
        case field.builtin_kind
        when FieldInfo::BuiltinKind::Completion
          raise EmitArtifact.builtin(:completion, @shell) if @shell
        when FieldInfo::BuiltinKind::Man
          raise EmitArtifact.builtin(:man) if @man
        when FieldInfo::BuiltinKind::Docs
          raise EmitArtifact.builtin(:markdown) if @docs
        end
      end
    end

    private def check_positionals(count : Int32, first : String?) : Nil
      return unless count > 0 && (@man || @docs || @shell.presence)
      noun = count > 1 ? "arguments" : "argument"
      raise ParseError.new("unexpected positional #{noun} for generator builtin: #{first.inspect}")
    end
  end
end
