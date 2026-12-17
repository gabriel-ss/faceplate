module Faceplate
  # Maps out-of-range process exit codes to a portable failure code.
  def self.clamp_exit_code(code : Int32) : Int32
    code.in?(0..255) ? code : 255
  end

  # Base for user-facing input and contract errors.
  class Error < Exception
  end

  class ParseError < Error
    getter suggestion : String?

    def initialize(message : String, @suggestion : String? = nil)
      super(message)
    end
  end

  # Rejects command names that cannot be safely embedded in generated output.
  class CommandNameError < ::ArgumentError
  end

  # A framework invariant or consumer wiring error, never bad user input.
  class InternalError < Exception
  end

  # Control flow used to terminate a run without entering the error hierarchy.
  class Sentinel < Exception
  end

  class ShowHelp < Sentinel
    getter target_path : Array(String)

    getter? implicit : Bool

    def initialize(@target_path : Array(String) = [] of String, @implicit : Bool = false)
      super("show help")
    end
  end

  class ShowVersion < Sentinel
    def initialize
      super("show version")
    end
  end

  class EmitArtifact < Sentinel
    enum Kind
      Completion
      Man
      Markdown
    end

    getter kind : Kind
    getter argument : String?

    def initialize(@kind : Kind, @argument : String? = nil)
      super("emit #{kind}")
    end
  end

  class Exit < Sentinel
    getter code : Int32

    def initialize(code : Int32, message : String? = nil)
      @code = ::Faceplate.clamp_exit_code(code)
      super(message)
    end
  end
end
