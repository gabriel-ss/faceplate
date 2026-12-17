require "../names"

module Faceplate
  module Generators
    def self.validate_command_name(name : String, generator : String, splice_context : String) : Nil
      unless SAFE_NAME.matches?(name)
        raise CommandNameError.new(
          "#{generator} command name #{name.inspect} contains unsafe characters — only letters, digits, `.`, `-`, and `_` are allowed (#{splice_context})"
        )
      end
    end

    def self.validate_command_path(command_name : String, generator : String, splice_context : String) : Array(String)
      segments = command_name.split(' ')
      segments.each { |seg| validate_command_name(seg, generator, splice_context) }
      segments
    end
  end
end
