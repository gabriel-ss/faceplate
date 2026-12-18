require "../spec_helper"

private class EnvironmentProbe < Faceplate::Command
  option search_path : String?, env: "PATH" do
    completion do |_, context|
      context.env.delete("PATH")
      [context.env.has_key?("PATH") ? "present" : "absent"]
    end
  end

  action :probe, flag: "--probe", early: true do |context|
    context.env.delete("PATH")
    context.stdout.puts context.env.has_key?("PATH") ? "present" : "absent"
    raise Faceplate::Exit.new(0)
  end

  def call : Int32?
    stdout.puts provided?(:search_path) ? "present" : "absent"
    0
  end
end

describe "environment lookup" do
  it "accepts the process environment directly and gives argv precedence" do
    args = [] of String
    EnvironmentProbe.parse(args).search_path.should eq ENV["PATH"]?
    EnvironmentProbe.parse(args, env: ENV).search_path.should eq ENV["PATH"]?
    EnvironmentProbe.parse(%w[--search-path override], env: ENV).search_path.should eq "override"
  end

  it "never falls back to the process for omitted keys in an injected hash" do
    EnvironmentProbe.parse([] of String, env: {"OTHER" => "value"}).search_path.should be_nil
    Faceplate::TestRunner.run(EnvironmentProbe).stdout.should eq "absent\n"
    Faceplate::TestRunner.run(EnvironmentProbe, env: ENV).stdout.should eq(ENV.has_key?("PATH") ? "present\n" : "absent\n")
  end

  it "returns independent environment copies to early actions and completions" do
    original = ENV["PATH"]?
    supplied = {"PATH" => "injected"}
    [["--probe"], ["__faceplate_complete", "--", "--search-path", ""]].each do |args|
      output = IO::Memory.new
      Faceplate::Runtime.run(EnvironmentProbe, args, stdout: output).should eq 0
      output.to_s.should eq(original ? "present\n" : "absent\n")
      ENV["PATH"]?.should eq original
      Faceplate::TestRunner.run(EnvironmentProbe, args, env: supplied).stdout.should eq "present\n"
      supplied.should eq({"PATH" => "injected"})
      Faceplate::TestRunner.run(EnvironmentProbe, args).stdout.should eq "absent\n"
    end
  end
end
