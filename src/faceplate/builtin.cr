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
  end
end
