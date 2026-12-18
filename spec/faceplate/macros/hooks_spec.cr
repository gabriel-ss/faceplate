require "../../spec_helper"

module HooksSpec
  class Plain < Faceplate::Command
    @@events = [] of String

    def self.events
      @@events
    end

    def self.reset_events
      @@events.clear
    end

    before do
      Plain.events << "before-1"
    end

    before do
      Plain.events << "before-2"
    end

    after do
      Plain.events << "after"
    end

    on_error do |err|
      Plain.events << "on-error: #{err.message}"
    end
  end
end

module HooksSpec
  class WithIO < Faceplate::Command
    before do
      stdout.puts "from-before-hook"
    end

    def call : Int32?
      0
    end
  end
end

module HooksSpec
  class Boom < Faceplate::Command
    on_error do |err|
      stderr.puts "caught: #{err.class}: #{err.message}"
    end

    def call : Int32?
      raise Faceplate::ParseError.new("kaboom from call")
    end
  end

  class GenericBoom < Faceplate::Command
    on_error do |err|
      stderr.puts "caught-generic: #{err.message}"
    end

    def call : Int32?
      raise "plain runtime error"
    end
  end

  class HelpSentinel < Faceplate::Command
    @@events = [] of String

    def self.events
      @@events
    end

    on_error do |err|
      HelpSentinel.events << "on-error: #{err.class}"
    end

    def call : Int32?
      0
    end
  end

  class SourceParseError < Faceplate::Command
    option port : Int32 = 8080, description: "Port"

    on_error do |err|
      stderr.puts "[on_error] saw #{err.class.name}"
    end

    def call : Int32?
      0
    end
  end

  class HookOrder < Faceplate::Command
    @@events = [] of String
    @@raise_in_call = false
    class_property events
    class_property raise_in_call

    before { HookOrder.events << "before" }
    after { HookOrder.events << "after" }
    on_error { |err| HookOrder.events << "on_error(#{err.class.name})" }

    def call : Int32?
      HookOrder.events << "call-start"
      raise "boom from call" if HookOrder.raise_in_call
      HookOrder.events << "call-end"
      0
    end
  end

  class AfterRaisesItself < Faceplate::Command
    @@events = [] of String
    class_property events

    after { AfterRaisesItself.events << "first"; raise "first-after-failed" }
    after { AfterRaisesItself.events << "second" }

    def call : Int32?
      AfterRaisesItself.events << "call"
      0
    end
  end

  class OnErrorHookRaises < Faceplate::Command
    @@log = [] of String
    class_property log

    on_error do |_err|
      OnErrorHookRaises.log << "first"
      raise "hook itself failed"
    end
    on_error do |_err|
      OnErrorHookRaises.log << "second"
    end

    def call : Int32?
      raise "call failed"
    end
  end

  class RouterLeaf < Faceplate::Command
    def call : Int32?
      stdout.puts "leaf ran"
      0
    end
  end

  class RouterWithHooks < Faceplate::Command
    @@log = [] of String
    class_property log

    before { RouterWithHooks.log << "before" }
    after { RouterWithHooks.log << "after" }

    subcommand RouterLeaf, as: "leaf"
  end

  class AfterRaisesExit < Faceplate::Command
    after do
      raise Faceplate::Exit.new(42, "custom exit")
    end

    def call : Int32?
      stdout.puts "call ran"
      0
    end
  end

  class OnErrorRaisesHelp < Faceplate::Command
    on_error do |_error|
      raise Faceplate::ShowHelp.new
    end

    def call : Int32?
      raise "boom"
    end
  end

  class AfterExitDuringError < Faceplate::Command
    after do
      raise Faceplate::Exit.new(0)
    end

    def call : Int32?
      raise "db down"
    end
  end

  class AfterExitMasksNonzeroReturn < Faceplate::Command
    after do
      raise Faceplate::Exit.new(0)
    end

    def call : Int32?
      5
    end
  end

  class CleanExitThenAfterExit < Faceplate::Command
    after do
      raise Faceplate::Exit.new(42)
    end

    def call : Int32?
      raise Faceplate::Exit.new(0)
    end
  end

  class AfterWarnOnBrokenStderr < Faceplate::Command
    after { raise "after boom" }

    def call : Int32?
      raise Faceplate::Exit.new(7)
    end
  end

  class BrokenStderr < IO
    def read(slice : Bytes) : Int32
      0
    end

    def write(slice : Bytes) : Nil
      raise ::IO::Error.new("Broken pipe (EPIPE)")
    end
  end

  class UnderscoreOnError < Faceplate::Command
    class_property? captured : Bool = false

    on_error { |_| @@captured = true }

    def call : Int32?
      raise "boom"
    end
  end

  class ColonNamedParent < Faceplate::Command
    before { stdout.puts "parent-colon" }

    def call : Int32?
      stdout.puts "call"
      0
    end
  end

  class UnderscoreNamedParent < Faceplate::Command
    before { stdout.puts "parent-underscore" }

    def call : Int32?
      stdout.puts "call"
      0
    end
  end

  class FallbackActionError < Faceplate::Command
    class_property hook_msg : String? = nil

    on_error do |err|
      FallbackActionError.hook_msg = "handled: #{err.message}"
    end

    option port : Int32 = 0
    action :dump, flag: "--dump" do
      raise ::Faceplate::Exit.new(0)
    end

    class Sub < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand Sub

    def call : Int32?
      0
    end
  end
end

describe "hook macros" do
  it "runs before hooks in declaration order" do
    HooksSpec::Plain.reset_events
    HooksSpec::Plain.new.__faceplate_run_before_hooks
    HooksSpec::Plain.events.should eq ["before-1", "before-2"]
  end

  it "exposes injected stdout/stderr to hook bodies" do
    result = Faceplate::TestRunner.run(HooksSpec::WithIO)
    result.success?.should be_true
    result.stdout.should contain "from-before-hook"
  end

  it "runs after hooks" do
    HooksSpec::Plain.reset_events
    HooksSpec::Plain.new.__faceplate_run_after_hooks
    HooksSpec::Plain.events.should eq ["after"]
  end

  it "passes the raised exception into on_error hooks" do
    HooksSpec::Plain.reset_events
    err = Faceplate::ParseError.new("boom")
    HooksSpec::Plain.new.__faceplate_run_on_error_hooks(err)
    HooksSpec::Plain.events.should eq ["on-error: boom"]
  end

  describe "runtime invokes on_error end-to-end" do
    it "fires the hook when call raises ParseError, then exits 2" do
      result = Faceplate::TestRunner.run(HooksSpec::Boom, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "caught: Faceplate::ParseError: kaboom from call"
      result.stderr.should contain "kaboom from call"
    end

    it "fires the hook for non-ParseError exceptions; safety net surfaces a clean error" do
      result = Faceplate::TestRunner.run(HooksSpec::GenericBoom, [] of String)
      result.exit_code.should eq 1
      result.stderr.should contain "caught-generic: plain runtime error"
      result.stderr.should contain "plain runtime error"
    end

    it "does NOT fire on_error for ShowHelp / ShowVersion sentinels" do
      HooksSpec::HelpSentinel.events.clear
      result = Faceplate::TestRunner.run(HooksSpec::HelpSentinel, ["--help"])
      result.success?.should be_true
      HooksSpec::HelpSentinel.events.should be_empty
    end

    it "fires on source-population failures" do
      result = Faceplate::TestRunner.run(HooksSpec::SourceParseError, ["--port", "garbage"])
      result.exit_code.should eq 2
      result.stderr.should contain "[on_error] saw"
      result.stderr.should contain "Faceplate::ParseError"
    end

    it "isolates later hooks when an on_error hook raises" do
      HooksSpec::OnErrorHookRaises.log = [] of String
      result = Faceplate::TestRunner.run(HooksSpec::OnErrorHookRaises, [] of String)
      result.exit_code.should eq 1
      HooksSpec::OnErrorHookRaises.log.should eq ["first", "second"]
      result.stderr.should contain "call failed"
      result.stderr.should contain "warning: an on_error hook raised"
      result.stderr.should_not contain "error: hook itself failed"
      result.stderr.should_not contain "__faceplate_hook"
    end

    it "accepts underscore as the on_error block argument" do
      HooksSpec::UnderscoreOnError.captured = false
      Faceplate::TestRunner.run(HooksSpec::UnderscoreOnError, [] of String)
      HooksSpec::UnderscoreOnError.captured?.should be_true
    end
  end

  describe "after hook ordering and isolation" do
    it "fires after on success" do
      HooksSpec::HookOrder.events = [] of String
      result = Faceplate::TestRunner.run(HooksSpec::HookOrder, [] of String)
      result.success?.should be_true
      HooksSpec::HookOrder.events.should eq ["before", "call-start", "call-end", "after"]
    end

    it "fires after when call raises, after on_error" do
      HooksSpec::HookOrder.events = [] of String
      HooksSpec::HookOrder.raise_in_call = true
      begin
        result = Faceplate::TestRunner.run(HooksSpec::HookOrder, [] of String)
        result.exit_code.should eq 1
      ensure
        HooksSpec::HookOrder.raise_in_call = false
      end

      HooksSpec::HookOrder.events.should eq [
        "before",
        "call-start",
        "on_error(Exception)",
        "after",
      ]
    end

    it "continues after hooks when one raises and logs the warning" do
      HooksSpec::AfterRaisesItself.events = [] of String
      result = Faceplate::TestRunner.run(HooksSpec::AfterRaisesItself, [] of String)
      result.success?.should be_true
      HooksSpec::AfterRaisesItself.events.should eq ["call", "first", "second"]
      result.stderr.should contain "warning: an after-hook raised"
      result.stderr.should contain "first-after-failed"
      result.stderr.should_not contain "__faceplate_hook"
    end

    it "lets after-hook Exit propagate the user's exit code" do
      result = Faceplate::TestRunner.run(HooksSpec::AfterRaisesExit, [] of String)
      result.exit_code.should eq 42
      result.stderr.should_not contain "warning:"
    end

    it "does not let an after-hook sentinel mask an in-flight error" do
      result = Faceplate::TestRunner.run(HooksSpec::AfterExitDuringError, [] of String)
      result.exit_code.should_not eq 0
      result.stderr.should contain "db down"
      result.stderr.should contain "warning: an after-hook raised"
    end

    it "does not let an after-hook Exit(0) mask a non-zero return code" do
      result = Faceplate::TestRunner.run(HooksSpec::AfterExitMasksNonzeroReturn, [] of String)
      result.exit_code.should eq 5
      result.stderr.should contain "warning: an after-hook raised"
    end

    it "preserves the in-flight exit code when the hook warning hits a broken stderr" do
      code = Faceplate::Runtime.run(
        HooksSpec::AfterWarnOnBrokenStderr, argv: [] of String,
        stdout: IO::Memory.new, stderr: HooksSpec::BrokenStderr.new,
        env: {} of String => String)
      code.should eq 7
    end

    it "lets an after-hook Exit take effect after a clean Exit(0) from call" do
      result = Faceplate::TestRunner.run(HooksSpec::CleanExitThenAfterExit, [] of String)
      result.exit_code.should eq 42
      result.stderr.should_not contain "warning:"
    end
  end

  describe "sentinels raised from hooks" do
    it "renders help from an on_error hook" do
      result = Faceplate::TestRunner.run(HooksSpec::OnErrorRaisesHelp, [] of String)
      result.stdout.should contain "Usage"
      result.stderr.should_not contain "warning:"
    end
  end

  describe "router auto-help hook bypass" do
    it "does not fire hooks when bare router invocation renders help" do
      HooksSpec::RouterWithHooks.log = [] of String
      result = Faceplate::TestRunner.run(HooksSpec::RouterWithHooks, [] of String)
      result.exit_code.should eq 0
      result.stdout.should contain "Usage:"
      result.stderr.should be_empty
      HooksSpec::RouterWithHooks.log.should be_empty
    end

    it "does not propagate parent hooks to registered children" do
      HooksSpec::RouterWithHooks.log = [] of String
      result = Faceplate::TestRunner.run(HooksSpec::RouterWithHooks, ["leaf"])
      result.success?.should be_true
      result.stdout.should contain "leaf ran"
      HooksSpec::RouterWithHooks.log.should be_empty
    end
  end

  describe "hook method names" do
    it "keeps distinct class names from sharing hook methods" do
      result_a = Faceplate::TestRunner.run(HooksSpec::ColonNamedParent, [] of String)
      result_b = Faceplate::TestRunner.run(HooksSpec::UnderscoreNamedParent, [] of String)
      result_a.stdout.should contain "parent-colon"
      result_b.stdout.should contain "parent-underscore"
    end
  end

  describe "dispatch errors" do
    it "does not construct a command or run its hooks for an unknown verb" do
      HooksSpec::FallbackActionError.hook_msg = nil
      result = Faceplate::TestRunner.run(HooksSpec::FallbackActionError,
        ["--dump", "--port", "not-an-int", "bogus-verb"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      HooksSpec::FallbackActionError.hook_msg.should be_nil
    end

    it "prefers matcher errors over dispatch errors" do
      result = Faceplate::TestRunner.run(HooksSpec::FallbackActionError,
        ["--dump", "--unknown-flag", "bogus-verb"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "unknown option"
      result.stderr.should_not contain "unknown command"
    end
  end
end
