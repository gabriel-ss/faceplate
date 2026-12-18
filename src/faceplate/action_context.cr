require "./environment"

module Faceplate
  struct ActionContext
    getter schema : Schema
    getter version : String?
    getter stdin : IO
    getter stdout : IO
    getter stderr : IO

    def initialize(@schema : Schema, @command_path : Array(String), @argv : Array(String),
                   @env : Environment, @stdin : IO, @stdout : IO, @stderr : IO, @version : String?)
    end

    def command_path : Array(String)
      @command_path.dup
    end

    def argv : Array(String)
      @argv.dup
    end

    def env : Hash(String, String)
      Faceplate.copy_environment(@env)
    end
  end
end
