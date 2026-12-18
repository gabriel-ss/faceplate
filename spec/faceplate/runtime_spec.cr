require "../spec_helper"

module RuntimeSpec
  class Greet < Faceplate::Command
    description "Greet a person"
    version "0.3.0"

    option times : UInt32 = 1, short: "t", description: "Number of greetings"
    flag shout, short: "s", description: "ALL CAPS"
    argument name : String, description: "Name to greet"

    def call : Int32?
      message = "Hello, #{name}"
      message = message.upcase if shout?
      times.times { stdout.puts message }
      0
    end
  end
end

module RuntimeBehaviorSpec
  class HelpBeatsBadEnv < Faceplate::Command
    option count : Int32, env: "RUNTIME_COUNT", description: "Count"

    def call : Int32?
      stdout.puts "count=#{count}"
      0
    end
  end

  class ProgramNameApp < Faceplate::Command
    builtin_man
    option verbose : Bool = false, short: "v", description: "Verbose"

    def call : Int32?
      0
    end
  end

  class ScopeNameApp < Faceplate::Command
    option level : String?

    class Sub < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand Sub, as: "sub"

    def call : Int32?
      0
    end
  end

  class GenericRaise < Faceplate::Command
    def call : Int32?
      raise "something internal went wrong"
    end
  end

  class BadInit < Faceplate::Command
    def initialize
      raise "init failed"
    end

    def call : Int32?
      0
    end
  end

  class RaisingName < Faceplate::Command
    class_property boom : Bool = true

    def self.faceplate_name : String
      raise "faceplate_name blew up" if boom
      "raising-name"
    end

    def call : Int32?
      0
    end
  end

  class BadInitWithBuiltins < Faceplate::Command
    description "Has a bad initialize"
    version "9.9.9"

    def initialize
      raise "init crashed"
    end

    def call : Int32?
      0
    end
  end

  class ParentWithCall < Faceplate::Command
    def call : Int32?
      stdout.puts "parent's call"
      0
    end
  end

  class ChildInheritsCall < ParentWithCall
    class Inner < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand Inner, as: "inner"
  end

  class RouterChild < Faceplate::Command
    def call : Int32?
      stdout.puts "child"
      0
    end
  end

  class PureRouter < Faceplate::Command
    subcommand RouterChild, as: "child"
  end

  class StrictRouter < PureRouter
    require_subcommand
  end

  abstract class SharedOptions < Faceplate::Command
    flag verbose, short: "v"
    option port : UInt16, env: "PORT"
  end

  class SharedLeaf < SharedOptions
    def call : Int32?
      stdout.puts "#{verbose?}:#{port}"
      0
    end
  end

  class SharedMiddle < SharedOptions
    subcommand SharedLeaf, as: "serve"
  end

  class SharedRoot < SharedOptions
    subcommand SharedMiddle, as: "db"

    def initialize
      raise "routers should not be constructed for help"
    end
  end

  module ModuleCall
    def call : Int32?
      stdout.puts "module-call ran"
      0
    end
  end

  class ModuleCallLeaf < Faceplate::Command
    include ModuleCall
  end

  class ModuleCallHybrid < Faceplate::Command
    include ModuleCall
    subcommand RouterChild, as: "child"
  end

  class ForcedTtyIO < IO::FileDescriptor
    def tty? : Bool
      true
    end
  end

  class HelpSubRouter < Faceplate::Command
    builtin_help subcommand: "help"
    subcommand RouterChild, as: "child"
  end

  class PureRouterPositionalError < Faceplate::Command
    class Sub < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand Sub
  end

  class DefaultArgCallApp < Faceplate::Command
    subcommand RouterChild, as: "child"

    def call(message = "default") : Int32?
      stdout.puts "ran with #{message}"
      0
    end
  end

  class BlockCallRouter < Faceplate::Command
    class Sub < Faceplate::Command
      def call : Int32?
        stdout.puts "sub"
        0
      end
    end

    subcommand Sub

    def call(&block)
      yield
      0
    end
  end

  struct Finicky
    include Faceplate::Parsable
    getter raw : String

    def initialize(@raw : String)
    end

    def self.parse(raw : String) : self
      raise KeyError.new("boom") if raw == "bad"
      new(raw)
    end
  end

  class FinickyEnvApp < Faceplate::Command
    option token : Finicky?, env: "FINICKY_TOK"

    def call : Int32?
      stdout.puts "token=#{token.try(&.raw)}"
      0
    end
  end

  struct InternalRaiser
    include Faceplate::Parsable
    getter raw : String

    def initialize(@raw : String)
    end

    def self.parse(raw : String) : self
      raise ::Faceplate::InternalError.new("wiring bug from env") if raw == "boom"
      new(raw)
    end
  end

  class InternalEnvApp < Faceplate::Command
    option token : InternalRaiser?, env: "INTERNAL_TOK"

    def call : Int32?
      0
    end
  end

  class ExitThroughErrorRescue < Faceplate::Command
    def call : Int32?
      raise ::Faceplate::Exit.new(3)
    rescue ex : ::Faceplate::Error
      stdout.puts "swallowed"
      99
    end
  end

  class ExitEmptyMessage < Faceplate::Command
    def call : Int32?
      raise ::Faceplate::Exit.new(4, "")
    end
  end

  class ExitOutOfRange < Faceplate::Command
    def call : Int32?
      raise ::Faceplate::Exit.new(256, "boom")
    end
  end

  class RaisesEmptyMessage < Faceplate::Command
    def call : Int32?
      raise ""
    end
  end

  class ReturnsOutOfRange < Faceplate::Command
    def call : Int32?
      256
    end
  end

  class RaisesControlCharMessage < Faceplate::Command
    def call : Int32?
      raise "boom\e]0;PWNED\a\nerror: forged"
    end
  end

  class HostileVersionApp < Faceplate::Command
    def self.faceplate_version : String?
      "1.0\e]0;PWNED\a\nOptions:"
    end

    def call : Int32?
      0
    end
  end

  class EmptyVersionChild < Faceplate::Command
    def self.faceplate_version : String?
      ""
    end

    def call : Int32?
      0
    end
  end

  class EmptyVersionRoot < Faceplate::Command
    version "9.9.9"
    subcommand EmptyVersionChild, as: "child"

    def call : Int32?
      0
    end
  end

  class ExitFromHelpApp < Faceplate::Command
    def self.format_help(schema, path, version = nil) : String
      raise ::Faceplate::Exit.new(3)
    end

    def call : Int32?
      0
    end
  end

  class BrokenPipeIO < IO
    def read(slice : Bytes) : Int32
      0
    end

    def write(slice : Bytes) : Nil
      raise ::IO::Error.from_os_error("write", Errno::EPIPE)
    end
  end

  class DiskFullIO < IO
    def read(slice : Bytes) : Int32
      0
    end

    def write(slice : Bytes) : Nil
      raise ::IO::Error.from_os_error("write", Errno::ENOSPC)
    end
  end

  class FlushFailsIO < IO
    def read(slice : Bytes) : Int32
      0
    end

    def write(slice : Bytes) : Nil
    end

    def flush
      raise ::IO::Error.from_os_error("flush", Errno::ENOSPC)
    end
  end

  class SubFlagChild < Faceplate::Command
    flag verbose, short: "v"

    def call : Int32?
      0
    end
  end

  class SubFlagRoot < Faceplate::Command
    subcommand SubFlagChild, as: "child"
  end

  class FallbackInitChild < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class FallbackInitRoot < Faceplate::Command
    action :boom, flag: "--boom" do
      stdout.puts "boom fired"
    end
    subcommand FallbackInitChild, as: "child"

    def initialize
      raise "init crashed"
    end

    def call : Int32?
      0
    end
  end

  class RaisingHelpApp < Faceplate::Command
    def self.format_help(schema, path, version = nil) : String
      raise "boom in format_help"
    end

    def call : Int32?
      0
    end
  end

  class DashSub < Faceplate::Command
    def call : Int32?
      stdout.puts "dash"
      0
    end
  end

  class UnderSub < Faceplate::Command
    def call : Int32?
      stdout.puts "under"
      0
    end
  end

  class DotSub < Faceplate::Command
    def call : Int32?
      stdout.puts "dot"
      0
    end
  end

  class LookalikeNames < Faceplate::Command
    subcommand DashSub, as: "foo-bar"
    subcommand UnderSub, as: "foo_bar"
    subcommand DotSub, as: "foo.bar"
  end
end

private def run(argv : Array(String), env = {} of String => String) : {Int32, String, String}
  inbuf = IO::Memory.new
  outbuf = IO::Memory.new
  errbuf = IO::Memory.new
  code = Faceplate::Runtime.run(
    RuntimeSpec::Greet,
    argv: argv,
    env: env,
    stdin: inbuf,
    stdout: outbuf,
    stderr: errbuf,
  )
  {code, outbuf.to_s, errbuf.to_s}
end

describe Faceplate::Runtime do
  it "dispatches sibling subcommands whose names differ only in `-`, `_` or `.`" do
    {"foo-bar" => "dash", "foo_bar" => "under", "foo.bar" => "dot"}.each do |name, expected|
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::LookalikeNames, [name])
      result.exit_code.should eq 0
      result.stdout.should eq "#{expected}\n"
    end
  end

  describe "happy path" do
    it "parses argv, runs the command, returns the exit code" do
      code, stdout, _ = run(["world"])
      code.should eq 0
      stdout.should eq "Hello, world\n"
    end

    it "honors options and flags" do
      code, stdout, _ = run(["-st", "3", "world"])
      code.should eq 0
      stdout.should eq "HELLO, WORLD\nHELLO, WORLD\nHELLO, WORLD\n"
    end
  end

  describe "--help / -h" do
    it "renders sectioned help and exits 0" do
      code, stdout, _ = run(["--help"])
      code.should eq 0
      stdout.should contain "Greet a person"
      stdout.should contain "Usage:"
      stdout.should contain "--times"
      stdout.should contain "Name to greet"
    end

    it "responds to -h too" do
      code, _, _ = run(["-h"])
      code.should eq 0
    end
  end

  describe "--version / -V" do
    it "prints the declared version" do
      code, stdout, _ = run(["--version"])
      code.should eq 0
      stdout.chomp.should eq "0.3.0"
    end
  end

  describe "errors" do
    it "exits 2 with a friendly message on parse errors" do
      code, _, stderr = run(["--unknown"])
      code.should eq 2
      stderr.should contain "unknown option"
    end

    it "includes a Levenshtein suggestion when one is found" do
      code, _, stderr = run(["--timez", "5", "world"])
      code.should eq 2
      stderr.should contain "times"
    end

    it "exits 2 when a required argument is missing" do
      code, _, stderr = run([] of String)
      code.should eq 2
      stderr.should contain "<NAME>"
    end

    it "wraps a bad type parse as a friendly ParseError, not a backtrace" do
      code, _, stderr = run(["--times", "notanint", "world"])
      code.should eq 2
      stderr.should contain "invalid value for `--times`"
      stderr.should contain "notanint"
      stderr.should_not contain "ArgumentError"
      stderr.should contain "Invalid UInt32"
    end
  end

  describe "builtin short-circuiting" do
    it "renders help when env-bound values would otherwise fail to parse" do
      result = Faceplate::TestRunner.run(
        RuntimeBehaviorSpec::HelpBeatsBadEnv,
        ["--help"],
        env: {"RUNTIME_COUNT" => "not-int"},
      )
      result.success?.should be_true
      result.stdout.should contain "Usage:"
      result.stdout.should contain "--count"
    end

    it "renders help with the command's own name under TestRunner (deterministic)" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::HelpBeatsBadEnv, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "help-beats-bad-env"
    end

    it "renders version when env-bound values would otherwise fail to parse" do
      result = Faceplate::TestRunner.run(
        RuntimeBehaviorSpec::HelpBeatsBadEnv,
        ["--version"],
        env: {"RUNTIME_COUNT" => "not-int"},
      )
      result.success?.should be_true
    end

    it "uses an explicit `program_name` for both help and generated artifacts" do
      stdout = IO::Memory.new
      Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ProgramNameApp, argv: ["--help"],
        stdout: stdout, stderr: IO::Memory.new, program_name: "custom-tool",
      )
      stdout.to_s.should contain "custom-tool"

      man = IO::Memory.new
      Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ProgramNameApp, argv: ["--generate-man"],
        stdout: man, stderr: IO::Memory.new, program_name: "custom-tool",
      )
      man.to_s.should contain "custom\\-tool"
      man.to_s.should_not contain "program-name-app"
    end

    it "scrubs control chars from an explicit `program_name` before rendering help" do
      stdout = IO::Memory.new
      Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ProgramNameApp, argv: ["--help"],
        stdout: stdout, stderr: IO::Memory.new, program_name: "evil\r\nOptions:\nforged",
      )
      out = stdout.to_s
      out.should_not contain "\r"
      out.should contain "evilOptions:forged"
    end

    it "falls back to File.basename(PROGRAM_NAME) when no program_name is given" do
      stdout = IO::Memory.new
      Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ProgramNameApp, argv: ["--help"],
        stdout: stdout, stderr: IO::Memory.new,
      )
      stdout.to_s.should contain ::File.basename(::PROGRAM_NAME)
    end

    it "names the root by the injected program_name in a parser scope error" do
      stderr = IO::Memory.new
      code = Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ScopeNameApp, argv: ["--level", "x", "sub"],
        stdout: IO::Memory.new, stderr: stderr, program_name: "exh",
      )
      code.should eq 2
      stderr.to_s.should contain "exh"
      stderr.to_s.should_not contain "scope-name-app"
    end

    it "surfaces the env parse failure without a builtin action" do
      result = Faceplate::TestRunner.run(
        RuntimeBehaviorSpec::HelpBeatsBadEnv,
        [] of String,
        env: {"RUNTIME_COUNT" => "not-int"},
      )
      result.exit_code.should eq 2
      result.stderr.should contain "invalid value"
    end

    it "skips the env parser entirely when argv sets that field" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::InternalEnvApp,
        ["--token", "good"], env: {"INTERNAL_TOK" => "boom"})
      result.success?.should be_true
    end

    it "lets argv override an invalid custom env value" do
      result = Faceplate::TestRunner.run(
        RuntimeBehaviorSpec::FinickyEnvApp,
        ["--token", "good"],
        env: {"FINICKY_TOK" => "bad"},
      )
      result.success?.should be_true
      result.stdout.should contain "token=good"
    end

    it "surfaces a user-Parsable env failure when argv doesn't override" do
      result = Faceplate::TestRunner.run(
        RuntimeBehaviorSpec::FinickyEnvApp,
        [] of String,
        env: {"FINICKY_TOK" => "bad"},
      )
      result.exit_code.should eq 2
    end

    it "propagates an InternalError from an env-bound Parsable to the exit-1 net" do
      result = Faceplate::TestRunner.run(
        RuntimeBehaviorSpec::InternalEnvApp,
        [] of String,
        env: {"INTERNAL_TOK" => "boom"},
      )
      result.exit_code.should eq 1
      result.stderr.should contain "wiring bug from env"
      result.stderr.should_not contain "invalid value"
    end

    it "renders help before user initialize runs" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::BadInitWithBuiltins, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Usage:"
    end

    it "renders version before user initialize runs" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::BadInitWithBuiltins, ["--version"])
      result.success?.should be_true
      result.stdout.chomp.should eq "9.9.9"
    end

    it "surfaces initialize errors when no builtin action short-circuits" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::BadInitWithBuiltins, [] of String)
      result.exit_code.should eq 1
      result.stderr.should contain "init crashed"
    end
  end

  describe "safety net" do
    it "prints clean errors for uncaught exceptions" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::GenericRaise, [] of String)
      result.exit_code.should eq 1
      result.stderr.should contain "error:"
      result.stderr.should contain "something internal went wrong"
      result.stderr.should_not contain "from src/"
    end

    it "appends a backtrace when FACEPLATE_BACKTRACE is set" do
      plain = Faceplate::TestRunner.run(RuntimeBehaviorSpec::GenericRaise, [] of String)
      with_bt = Faceplate::TestRunner.run(
        RuntimeBehaviorSpec::GenericRaise, [] of String,
        env: {"FACEPLATE_BACKTRACE" => "1"},
      )
      with_bt.exit_code.should eq 1
      with_bt.stderr.should contain "something internal went wrong"
      with_bt.stderr.lines.size.should be > plain.stderr.lines.size
    end

    it "omits the backtrace without FACEPLATE_BACKTRACE" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::GenericRaise, [] of String)
      result.stderr.should_not contain ".cr:"
    end

    it "prints clean errors for initialize failures" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::BadInit, [] of String)
      result.exit_code.should eq 1
      result.stderr.should contain "init failed"
      result.stderr.should_not contain "from src/"
    end

    it "does not let a user's `rescue Faceplate::Error` swallow a control-flow sentinel" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::ExitThroughErrorRescue, [] of String)
      result.exit_code.should eq 3
      result.stdout.should_not contain "swallowed"
    end

    it "prints no stray blank line for an empty Exit message" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::ExitEmptyMessage, [] of String)
      result.exit_code.should eq 4
      result.stderr.should eq ""
    end

    it "reports an out-of-range Exit code as the binary would (8-bit clamp)" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::ExitOutOfRange, [] of String)
      result.exit_code.should eq 255
      result.stderr.should contain "boom"
    end

    it "falls back to the class name for an empty exception message" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::RaisesEmptyMessage, [] of String)
      result.exit_code.should eq 1
      result.stderr.should match(/error: \S/)
    end

    it "clamps an out-of-range `call` return like Exit (256 → 255)" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::ReturnsOutOfRange, [] of String)
      result.exit_code.should eq 255
    end

    it "exits cleanly on a broken stderr pipe for a parse error" do
      code = Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ReturnsOutOfRange, argv: ["--bogus"],
        stdout: IO::Memory.new, stderr: RuntimeBehaviorSpec::BrokenPipeIO.new,
        env: {} of String => String)
      code.should eq 2
    end

    it "exits cleanly on a broken stderr pipe for an uncaught error" do
      code = Faceplate::Runtime.run(
        RuntimeBehaviorSpec::RaisesEmptyMessage, argv: [] of String,
        stdout: IO::Memory.new, stderr: RuntimeBehaviorSpec::BrokenPipeIO.new,
        env: {} of String => String)
      code.should eq 1
    end

    it "exits cleanly on a broken stdout pipe while rendering help" do
      code = Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ReturnsOutOfRange, argv: ["--help"],
        stdout: RuntimeBehaviorSpec::BrokenPipeIO.new, stderr: IO::Memory.new,
        env: {} of String => String)
      code.should eq 0
    end

    it "does not mistake closed output without an errno for a broken pipe" do
      output = IO::Memory.new
      output.close
      errors = IO::Memory.new
      code = Faceplate::Runtime.run(RuntimeSpec::Greet, ["--help"], stdout: output, stderr: errors)
      code.should eq 1
      errors.to_s.should contain "error:"
    end

    it "does NOT exit 0 when a render write fails with a device errno (ENOSPC)" do
      code = Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ReturnsOutOfRange, argv: ["--help"],
        stdout: RuntimeBehaviorSpec::DiskFullIO.new, stderr: IO::Memory.new,
        env: {} of String => String)
      code.should eq 1
    end

    it "surfaces a buffered ENOSPC that only fails at the flush, not exit 0" do
      code = Faceplate::Runtime.run(
        RuntimeBehaviorSpec::ReturnsOutOfRange, argv: ["--help"],
        stdout: RuntimeBehaviorSpec::FlushFailsIO.new, stderr: IO::Memory.new,
        env: {} of String => String)
      code.should eq 1
    end

    it "flattens control chars in an uncaught exception message" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::RaisesControlCharMessage, [] of String)
      result.exit_code.should eq 1
      result.stderr.should_not contain "\e"
      result.stderr.should_not contain "\n\e"
      result.stderr.lines.size.should eq 1
    end

    it "honors an Exit raised from a format_help override" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::ExitFromHelpApp, ["--help"])
      result.exit_code.should eq 3
    end
  end

  describe "version resolution and cascade" do
    it "emits a developer `faceplate_version` override verbatim" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::HostileVersionApp, ["--version"])
      result.exit_code.should eq 0
      result.stdout.should eq "1.0\e]0;PWNED\a\nOptions:\n"
    end

    it "cascades to the parent version when a child's version is empty" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::EmptyVersionRoot, ["child", "--version"])
      result.exit_code.should eq 0
      result.stdout.chomp.should eq "9.9.9"
    end

    it "catches a raise from the name resolution and still restores Colorize" do
      saved = Colorize.enabled?
      Colorize.enabled = true
      begin
        stderr = IO::Memory.new
        code = Faceplate::Runtime.run(
          RuntimeBehaviorSpec::RaisingName,
          argv: [] of String,
          stdout: IO::Memory.new,
          stderr: stderr,
        )
        code.should eq 1
        stderr.to_s.should contain "error:"
        stderr.to_s.should contain "faceplate_name blew up"
        Colorize.enabled?.should be_true
      ensure
        Colorize.enabled = saved
      end
    end

    it "lets a raising faceplate_name escape TestRunner (the harness resolves the display name eagerly)" do
      expect_raises(Exception, "faceplate_name blew up") do
        Faceplate::TestRunner.run(RuntimeBehaviorSpec::RaisingName, [] of String)
      end
    end
  end

  describe "router default behavior" do
    it "uses an inherited call method instead of router auto-help" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::ChildInheritsCall, [] of String)
      result.success?.should be_true
      result.stdout.should contain "parent's call"
    end

    it "runs a module-provided call on bare invocation instead of help" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::ModuleCallLeaf, [] of String)
      result.exit_code.should eq 0
      result.stdout.should contain "module-call ran"
      result.stdout.should_not contain "Usage"
    end

    it "runs a module-provided call for a hybrid (module call + subcommand)" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::ModuleCallHybrid, [] of String)
      result.exit_code.should eq 0
      result.stdout.should contain "module-call ran"
      result.stdout.should_not contain "Usage"
    end

    it "shows help successfully on an omitted verb by default" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::PureRouter)
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
      result.stdout.should contain "child"
      result.stderr.should be_empty
    end

    it "accepts shared options on every router and applies them to the leaf" do
      app = RuntimeBehaviorSpec::SharedRoot
      result = Faceplate::TestRunner.run(app, %w[-v db --port 8080 serve])
      result.exit_code.should eq 0
      result.stdout.should eq "true:8080\n"
      result = Faceplate::TestRunner.run(app, %w[db serve --verbose], env: {"PORT" => "443"})
      result.stdout.should eq "true:443\n"
      Faceplate::TestRunner.run(app, %w[db serve]).exit_code.should eq 2
    end

    it "does not construct a router or require its options to render help" do
      app = RuntimeBehaviorSpec::SharedRoot
      [([] of String), %w[-v db]].each do |argv|
        result = Faceplate::TestRunner.run(app, argv, env: {"PORT" => "bad"})
        result.exit_code.should eq 0
        result.stdout.should contain "--port"
        result.stderr.should be_empty
      end
    end

    it "keeps explicit help successful and invalid verbs erroneous in strict mode" do
      app = RuntimeBehaviorSpec::StrictRouter
      Faceplate::TestRunner.run(app, %w[--help]).exit_code.should eq 0
      Faceplate::TestRunner.run(app, %w[child]).stdout.should eq "child\n"
      Faceplate::TestRunner.run(app, %w[missing]).exit_code.should eq 2
    end

    it "renders help to stderr and exits 2 when the router requires a verb" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::StrictRouter, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "Usage"
      result.stderr.should contain "child"
      result.stdout.should be_empty
    end

    it "does not leak ANSI into a non-TTY stderr for implicit router help when stdout is a TTY" do
      devnull = File.open(File::NULL, "w")
      begin
        forced_tty = RuntimeBehaviorSpec::ForcedTtyIO.new(devnull.fd, close_on_finalize: false)
        stderr = IO::Memory.new
        code = Faceplate::Runtime.run(
          RuntimeBehaviorSpec::StrictRouter,
          argv: [] of String,
          env: {} of String => String,
          stdin: IO::Memory.new,
          stdout: forced_tty,
          stderr: stderr,
        )
        code.should eq 2
        stderr.to_s.should contain "Usage"
        stderr.to_s.should_not contain "\e["
      ensure
        devnull.close
      end
    end

    it "renders explicit --help to stdout and exits 0 for a pure router" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::PureRouter, ["--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
      result.stdout.should contain "child"
    end

    it "renders the explicit `help` subcommand to stdout and exits 0 for a pure router" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::HelpSubRouter, ["help"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
      result.stdout.should contain "child"
    end

    it "still dispatches pure-router subcommands" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::PureRouter, ["child"])
      result.exit_code.should eq 0
      result.stdout.should contain "child\n"
    end

    it "surfaces parse errors on unknown options for pure routers" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::PureRouter, ["--unknown"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "unknown"
    end

    it "errors on post-terminator positionals for pure routers" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::PureRouterPositionalError, ["--", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "unexpected positional"
    end

    it "still renders pure-router help on bare invocation after positional checks" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::PureRouterPositionalError, [] of String)
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
    end

    it "runs a zero-arg-callable method with default arguments" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::DefaultArgCallApp, [] of String)
      result.stdout.should contain "ran with default"
    end

    it "does not treat a block-required call overload as a runnable call" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::BlockCallRouter, [] of String)
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
      result.stdout.should contain "sub"
    end
  end

  describe "dispatch-failure fallback error accuracy" do
    it "reports a subcommand-only flag used pre-verb as an unknown option" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::SubFlagRoot, ["--verbose", "bogus"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown option"
      result.stderr.should contain "--verbose"
    end

    it "still fires --help on dispatch failure" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::SubFlagRoot, ["--help", "bogus"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
    end

    it "does not instantiate the command for user actions on failed dispatch" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::FallbackInitRoot, ["--boom", "bogus"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      result.stderr.should_not contain "init crashed"
    end
  end

  describe "render-branch safety net" do
    it "catches an exception from a user format_* override instead of escaping run" do
      result = Faceplate::TestRunner.run(RuntimeBehaviorSpec::RaisingHelpApp, ["--help"])
      result.exit_code.should eq 1
      result.stderr.should contain "error:"
      result.stderr.should contain "boom in format_help"
    end
  end
end
