require "../spec_helper"

module TestRunnerSpec
  class Echo < Faceplate::Command
    argument message : String

    def call : Int32?
      stdout.puts message
      0
    end
  end

  class StdinUpcase < Faceplate::Command
    def call : Int32?
      stdout.puts stdin.gets_to_end.upcase
      0
    end
  end
end

describe Faceplate::TestRunner do
  it "runs a command in-process and captures stdout" do
    result = Faceplate::TestRunner.run(TestRunnerSpec::Echo, ["hello"])
    result.success?.should be_true
    result.exit_code.should eq 0
    result.stdout.should eq "hello\n"
    result.stderr.should be_empty
  end

  it "captures stderr on parse errors" do
    result = Faceplate::TestRunner.run(TestRunnerSpec::Echo, ["--bogus"])
    result.success?.should be_false
    result.exit_code.should eq 2
    result.stderr.should contain "unknown option"
  end

  it "does not call ::exit (would crash the test process)" do
    Faceplate::TestRunner.run(TestRunnerSpec::Echo, ["hi"]).should be_a(Faceplate::TestRunner::Result)
  end

  it "feeds scripted stdin to the command" do
    result = Faceplate::TestRunner.run(
      TestRunnerSpec::StdinUpcase,
      [] of String,
      stdin: IO::Memory.new("piped text"),
    )
    result.success?.should be_true
    result.stdout.should eq "PIPED TEXT\n"
  end
end
