require "../spec_helper"

module EarlyActionSpec
  class Bespoke < Faceplate::Command
    disable_builtins
    option port : Int32, env: "PORT"

    def initialize
      raise "must not instantiate"
    end

    action :help, flag: "--help", short: "h", early: true do |ctx|
      ctx.stdout.puts "custom #{ctx.command_path.join(' ')}: #{ctx.schema.command_name}"
      ctx.stderr.puts ctx.env["LANG"]?
      raise Faceplate::Exit.new(0)
    end

    action :version, flag: "--version", short: "V", early: true do |ctx|
      ctx.stdout.puts "release #{ctx.version || "dev"} (#{ctx.stdin.gets})"
      raise Faceplate::Exit.new(4)
    end

    def call : Int32?
      raise "must not run"
    end
  end

  class Router < Faceplate::Command
    version "1.2.3"
    subcommand Bespoke, as: "serve", aliases: %w[s]

    action :help, flag: "--help", short: "h", early: true do |ctx|
      ctx.stdout.puts ctx.schema.subcommands.map(&.canonical).join(",")
      raise Faceplate::Exit.new(0)
    end

    action :inspect_args, short: "i", early: true do |ctx|
      ctx.stdout.puts ctx.argv.join("|")
      raise Faceplate::Exit.new(0)
    end

    action :note, flag: "--note", early: true do |ctx|
      ctx.stdout.puts "noted"
    end
  end

  abstract class Base < Faceplate::Command
    action :usage, flag: "--usage", short: "u", early: true do |ctx|
      ctx.stdout.puts "welcome #{ctx.command_path.last}"
      raise Faceplate::ShowHelp.new
    end

    action :release, flag: "--release", early: true do
      raise Faceplate::ShowVersion.new
    end
  end

  class Worker < Base
    completion_protocol
    description "Work on a task"
    version "2.0"
    class_property events = [] of String
    option task : String = "default", env: "TASK", short: "t"
    flag quiet, short: "q"
    argument extras : Array(String)

    action :probe, flag: "--probe", short: "p", early: true do |context|
      Worker.events << "early"
      context.argv.clear
      context.command_path.clear
      context.env.clear
      context.stdout.puts "#{context.command_path.join(' ')} #{context.argv.join('|')} #{context.env["TASK"]?}"
    end

    action :dump, flag: "--dump", short: "d" do
      Worker.events << "late:#{task}"
    end

    action :bad, flag: "--bad", early: true do |_|
      raise Faceplate::ParseError.new("custom error")
    end

    action :boom, flag: "--boom", early: true do
      raise "failed early"
    end

    def initialize
      Worker.events << "init"
    end

    before { Worker.events << "before" }
    on_error { Worker.events << "error" }
    after { Worker.events << "after" }

    def call : Int32?
      Worker.events << "call"
      0
    end
  end
end

describe "early actions" do
  before_each { EarlyActionSpec::Worker.events.clear }

  it "lets a pure router replace help while retaining the builtin version" do
    app = EarlyActionSpec::Router
    custom = app.schema.find_action_by_flag("help").not_nil!
    custom.early?.should be_true
    custom.builtin?.should be_false
    version = app.schema.find_action_by_flag("version").not_nil!
    version.early?.should be_true
    version.builtin?.should be_true
    Faceplate::TestRunner.run(app, ["--help"]).stdout.should eq "serve\n"
    Faceplate::TestRunner.run(app, ["--version"]).stdout.should eq "1.2.3\n"
    Faceplate::TestRunner.run(app).stdout.should contain "Usage:"
  end

  it "resolves aliases and passes injected IO, environment and the leaf schema before initialization" do
    result = Faceplate::TestRunner.run(EarlyActionSpec::Router, %w[s -h], env: {"LANG" => "pt", "PORT" => "bad"}, program_name: "tool")
    result.exit_code.should eq 0
    result.stdout.should eq "custom tool serve: bespoke\n"
    result.stderr.should eq "pt\n"
    result = Faceplate::TestRunner.run(EarlyActionSpec::Router, %w[serve --version], stdin: IO::Memory.new("abc\n"))
    result.exit_code.should eq 4
    result.stdout.should eq "release 1.2.3 (abc)\n"
  end

  it "allows custom actions to win only before a failed dispatch and exposes the original argv" do
    app = EarlyActionSpec::Router
    Faceplate::TestRunner.run(app, %w[-i bogus tail]).stdout.should eq "-i|bogus|tail\n"
    Faceplate::TestRunner.run(app, %w[--help bogus]).stdout.should eq "serve\n"
    result = Faceplate::TestRunner.run(app, %w[--note bogus])
    result.exit_code.should eq 2
    result.stdout.should eq "noted\n"
    result.stderr.should contain "unknown command"
    result = Faceplate::TestRunner.run(app, %w[bogus --help])
    result.exit_code.should eq 2
    result.stdout.should be_empty
  end

  it "delegates inherited actions to the standard renderer, with or without a context argument" do
    result = Faceplate::TestRunner.run(EarlyActionSpec::Worker, %w[-quZ], program_name: "tool")
    result.exit_code.should eq 0
    result.stdout.should start_with("welcome tool\ntool 2.0")
    result.stdout.should contain "Work on a task"
    Faceplate::TestRunner.run(EarlyActionSpec::Worker, ["--release"]).stdout.should eq "2.0\n"
    EarlyActionSpec::Worker.events.should be_empty
  end

  it "runs returning early handlers in order exactly once, without changing the inputs" do
    argv = %w[-dpp]
    env = {"TASK" => "deploy"}
    result = Faceplate::TestRunner.run(EarlyActionSpec::Worker, argv, env)
    result.exit_code.should eq 0
    result.stdout.should eq "worker -dpp deploy\n" * 2
    EarlyActionSpec::Worker.events.should eq %w[early early init late:deploy before call after]
    argv.should eq %w[-dpp]
    env.should eq({"TASK" => "deploy"})
  end

  it "stops at the first terminating early action without firing queued instance actions" do
    result = Faceplate::TestRunner.run(EarlyActionSpec::Worker, %w[--dump --probe --release --boom --help])
    result.exit_code.should eq 0
    result.stdout.lines.last.should eq "2.0"
    EarlyActionSpec::Worker.events.should eq ["early"]
  end

  it "does not execute early handlers during the completion protocol" do
    result = Faceplate::TestRunner.run(EarlyActionSpec::Worker, %w[__faceplate_complete -- --probe --])
    result.exit_code.should eq 0
    result.stdout.should contain "--probe"
    EarlyActionSpec::Worker.events.should be_empty
  end

  it "does not fire actions during parse, including inherited early handlers" do
    app = EarlyActionSpec::Worker
    app.parse(%w[--probe --dump --usage --release --task job]).task.should eq "job"
    EarlyActionSpec::Worker.events.should eq ["init"]
    expect_raises(Faceplate::ParseError) { app.parse(["--probe=yes"]) }
  end

  it "honors value slots, terminators and malformed flags" do
    app = EarlyActionSpec::Worker
    Faceplate::TestRunner.run(app, %w[-t --probe -- -p]).success?.should be_true
    [%w[--probe=yes], %w[-p=yes], %w[--unknown --probe]].each do |argv|
      Faceplate::TestRunner.run(app, argv).exit_code.should eq 2
    end
    EarlyActionSpec::Worker.events.should_not contain "early"
  end

  it "reports early handler errors without swallowing them or invoking instance hooks" do
    result = Faceplate::TestRunner.run(EarlyActionSpec::Worker, ["--bad"])
    result.exit_code.should eq 2
    result.stderr.should contain "custom error"
    result = Faceplate::TestRunner.run(EarlyActionSpec::Worker, ["--boom"])
    result.exit_code.should eq 1
    result.stderr.should contain "failed early"
    EarlyActionSpec::Worker.events.should be_empty
  end
end
