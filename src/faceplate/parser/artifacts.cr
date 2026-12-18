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
      if positionals > 0 && (@man || @docs || @shell.presence)
        raise ParseError.new("unexpected positional argument#{positionals > 1 ? "s" : ""} for generator builtin: #{first.inspect}")
      end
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
  end
end
