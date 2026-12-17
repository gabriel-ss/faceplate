require "./command"
require "./runtime"

module Faceplate
  module TestRunner
    extend self

    record Result, exit_code : Int32, stdout : String, stderr : String do
      def success?
        exit_code == 0
      end
    end

    def run(
      app : ::Faceplate::Command.class,
      argv : Array(String) = [] of String,
      env : Hash(String, String) = {} of String => String,
      stdin : IO = IO::Memory.new,
      program_name : String? = nil,
    ) : Result
      stdout = IO::Memory.new
      stderr = IO::Memory.new
      code = ::Faceplate::Runtime.run(
        app, argv: argv, env: env, stdin: stdin, stdout: stdout, stderr: stderr,
        program_name: program_name || app.faceplate_name,
      )
      Result.new(exit_code: code, stdout: stdout.to_s, stderr: stderr.to_s)
    end
  end
end
