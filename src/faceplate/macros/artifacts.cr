require "../command"
require "../generators/completion"
require "../generators/docs"
require "../generators/man"

module Faceplate
  abstract class Command
    macro __faceplate_if_generator(kind, &block)
      {%
        enabled = ::Faceplate::Command.all_subclasses.any? do |command|
          command.constant("FACEPLATE_BUILTIN_FLAGS_EMITTED").includes?(kind.id) ||
            command.constant("FACEPLATE_BUILTIN_SUBS_EMITTED").includes?(kind.id)
        end
      %}
      {% if enabled %}{{ block.body }}{% end %}
    end
  end

  class EmitArtifact
    private alias Renderer = Proc(Command.class, Array(String), String?, String?, String)

    def self.new(kind : Kind, argument : String? = nil)
      renderer = case kind
                 in .completion? then ->EmitArtifact.completion(Command.class, Array(String), String?, String?)
                 in .man?        then ->EmitArtifact.man(Command.class, Array(String), String?, String?)
                 in .markdown?   then ->EmitArtifact.markdown(Command.class, Array(String), String?, String?)
                 end
      new(kind, argument, renderer)
    end

    private def initialize(kind : Kind, argument : String?, @renderer : Renderer?)
      initialize(kind, argument)
    end

    def self.builtin(kind : Kind, argument : String? = nil) : self
      {% for builtin, renderer in {completion: :completion, man: :man, docs: :markdown} %}
        ::Faceplate::Command.__faceplate_if_generator({{ builtin.symbolize }}) do
          if kind.{{ renderer.id }}?
            return new(kind, argument, ->EmitArtifact.{{ renderer.id }}(Command.class, Array(String), String?, String?))
          end
        end
      {% end %}
      new(kind, argument, nil)
    end

    def render(command : Command.class, names : Array(String), version : String?) : String
      renderer = @renderer || raise InternalError.new("no builtin renderer for #{kind}")
      renderer.call(command, names, version, argument)
    end

    protected def self.completion(command : Command.class, names : Array(String), version : String?, argument : String?) : String
      shell = argument.presence || raise ParseError.new("completion requires a shell argument (bash, zsh, fish)")
      Generators::Completion.generate(shell, command, command_name: names.first)
    end

    protected def self.man(command : Command.class, names : Array(String), version : String?, argument : String?) : String
      Generators::Man.render(command, command_name: names.join(' '), version: version)
    end

    protected def self.markdown(command : Command.class, names : Array(String), version : String?, argument : String?) : String
      Generators::Docs.render(command, command_name: names.join(' '), version: version)
    end
  end
end
