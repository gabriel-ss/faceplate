require "../spec_helper"

module ParseSpec
  class Options < Faceplate::Command
    option host : String = "localhost"
    option port : UInt16 = 8080, env: "PORT", short: "p" do
      validate { |port| port > 0 || "must be positive" }
    end
    flag verbose, short: "v"
    argument files : Array(Path)
  end

  class Task < Faceplate::Command
    class_property events = [] of String
    builtin_man
    builtin_completion
    builtin_docs
    option task : String do
      validate do |value|
        Task.events << "validate"
        !value.empty? || "empty task"
      end
    end
    group :scope, require: :at_most_one do
      flag local
      flag remote
    end
    flag force, requires: "remote"
    action :dump, flag: "--dump", short: "d" do
      Task.events << "action"
    end
    before { Task.events << "before" }
    after { Task.events << "after" }
    on_error { Task.events << "error" }

    def call : Int32?
      Task.events << "call"
      0
    end
  end

  class Router < Faceplate::Command
    subcommand Task, as: "run", aliases: %w[r]
  end

  class Root < Faceplate::Command
    subcommand Router, as: "jobs"
  end
end

describe ".parse" do
  before_each { ParseSpec::Task.events.clear }

  it "returns a statically typed instance without requiring a call method" do
    argv = %w[-vp9000 one two]
    options = ParseSpec::Options.parse(argv, env: {"PORT" => "invalid"})
    options.host.should eq "localhost"
    options.port.should eq 9000_u16
    options.verbose?.should be_true
    options.files.should eq [Path["one"], Path["two"]]
    argv.should eq %w[-vp9000 one two]
    ParseSpec::Options.parse([] of String, env: {"PORT" => "80"}).port.should eq 80_u16
    ParseSpec::Options.parse([] of String, env: {} of String => String).port.should eq 8080_u16
  end

  it "does not silently run a parse-only declaration" do
    result = Faceplate::TestRunner.run(ParseSpec::Options)
    result.exit_code.should eq 1
    result.stderr.should contain ".parse"
  end

  it "resolves nested aliases to the validated leaf without executing it" do
    command = ParseSpec::Root.parse(%w[jobs r --task test --remote -d])
    command.as(ParseSpec::Task).task.should eq "test"
    ParseSpec::Task.events.should eq ["validate"]
  end

  it "requires a verb on pure routers and rejects unknown verbs" do
    expect_raises(Faceplate::ParseError, /missing subcommand/) { ParseSpec::Root.parse(["jobs"]) }
    expect_raises(Faceplate::ParseError, /unknown command/) { ParseSpec::Root.parse(["jobs", "bogus"]) }
  end

  it "checks action syntax but never executes actions or renders builtins" do
    parsed = ParseSpec::Task.parse(%w[--task test --help --version --dump --generate-man --generate-docs --generate-completion bash])
    parsed.task.should eq "test"
    expect_raises(Faceplate::ParseError) { ParseSpec::Task.parse(%w[--task test --dump=yes]) }
    expect_raises(Faceplate::ParseError) { ParseSpec::Task.parse(%w[--task test --generate-completion]) }
    ParseSpec::Task.events.should eq ["validate"]
  end

  it "raises parse errors without calling error hooks or bypassing constraints" do
    expect_raises(Faceplate::ParseError, /missing required/) { ParseSpec::Task.parse(["--help"]) }
    expect_raises(Faceplate::ParseError, /at most one/) { ParseSpec::Task.parse(%w[--task test --local --remote]) }
    expect_raises(Faceplate::ParseError, /requires/) { ParseSpec::Task.parse(%w[--task test --force]) }
    expect_raises(Faceplate::ParseError, /empty task/) { ParseSpec::Task.parse(["--task="]) }
    expect_raises(Faceplate::ParseError, /positive/) { ParseSpec::Options.parse(["--port=0"]) }
    expect_raises(Faceplate::ParseError) { ParseSpec::Options.parse(["--port=bad"]) }
    ParseSpec::Task.events.should eq ["validate"]
  end

  it "preserves run's action, validation and hook ordering" do
    result = Faceplate::TestRunner.run(ParseSpec::Root, %w[jobs run --dump --task test])
    result.success?.should be_true
    ParseSpec::Task.events.should eq %w[action validate before call after]
  end
end
