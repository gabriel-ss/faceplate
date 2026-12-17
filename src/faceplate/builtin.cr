require "./command"
require "./errors"
require "./macros/meta"
require "./macros/option"
require "./macros/subcommand"
require "./macros/action"
require "./macros/builtins"
require "./macros/finalize"

module Faceplate
  # Internal command implementations emitted by the `builtin_*` macros.
  module Builtin
    class HelpCommand < Faceplate::Command
      disable_builtins
      description "Show help for a command"
      argument target_path : Array(String), description: "Subcommand path (e.g. `db migrate`)"

      def call : Int32?
        raise ::Faceplate::ShowHelp.new(target_path)
      end
    end

    class VersionCommand < Faceplate::Command
      disable_builtins
      description "Show version"

      def call : Int32?
        raise ::Faceplate::ShowVersion.new
      end
    end

    class CompletionCommand < Faceplate::Command
      disable_builtins
      description "Generate shell completion script"
      argument shell : String, description: "Target shell (bash, zsh, fish)" do
        completion { |_partial| %w[bash zsh fish] }
      end

      def call : Int32?
        raise ::Faceplate::EmitArtifact.new(::Faceplate::EmitArtifact::Kind::Completion, shell)
      end
    end

    class ManCommand < Faceplate::Command
      disable_builtins
      description "Generate man page (roff)"

      def call : Int32?
        raise ::Faceplate::EmitArtifact.new(::Faceplate::EmitArtifact::Kind::Man)
      end
    end

    class DocsCommand < Faceplate::Command
      disable_builtins
      description "Generate Markdown documentation"

      def call : Int32?
        raise ::Faceplate::EmitArtifact.new(::Faceplate::EmitArtifact::Kind::Markdown)
      end
    end
  end
end
