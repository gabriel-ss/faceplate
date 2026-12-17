require "../spec_helper"

module CompatibilitySpec
  class Settings < Faceplate::Command
    option port : Int32 = 80, env: "PORT"
    option region : String = "local", env: "REGION"
    option tags : Array(String), env: "TAGS", env_split: ","
    option retries : Int32 = 1, env: "RETRIES"

    on_error do |err|
      stdout.puts "#{region}:#{port} #{tags.join(',')} #{retries} #{err.class}"
    end

    action :dump, flag: "--dump", short: "d" do
      stdout.puts "#{region}:#{port}"
      raise Faceplate::Exit.new(0)
    end

    def call : Int32?
      stdout.puts "called"
      0
    end
  end

  struct CustomValue
    include Faceplate::Parsable
    class_property reads = 0

    def self.parse(raw : String) : self
      self.reads += 1
      raise Faceplate::Exit.new(9) if raw == "stop"
      new
    end
  end

  class CustomEnv < Faceplate::Command
    option token : CustomValue?, env: "TOKEN"
    option region : String = "local", env: "REGION"
    option port : Int32 = 80 do
      validate { |value| value > 0 }
    end
    on_error { stdout.puts region }

    def call : Int32?
      0
    end
  end

  class Cluster < Faceplate::Command
    option verbose : Int32 = 0, short: "v", accumulate: true, env: "COUNT"
    flag trace, short: "t"
    on_error { stdout.puts "#{verbose}:#{trace?}" }

    def call : Int32?
      0
    end
  end

  class DocsBase < Faceplate::Command
    builtin_docs flag: "--markdown"

    def call : Int32?
      stdout.puts "called"
      0
    end
  end

  class InheritedGenerators < DocsBase
    builtin_man
    builtin_completion
  end

  class LocalGenerators < Faceplate::Command
    builtin_docs
    builtin_man
    builtin_completion
  end

  class SwitchLeaf < Faceplate::Command
    flag verbose, short: "v"
    option level : String?, short: "l"

    def call : Int32?
      stdout.puts "#{verbose?} #{level}"
      0
    end
  end

  class CountRoot < Faceplate::Command
    option verbose : Int32 = 0, short: "v", accumulate: true
    subcommand SwitchLeaf, as: "child"

    def call : Int32?
      stdout.puts verbose
      0
    end
  end

  class OtherLeaf < Faceplate::Command
    option level : String?, short: "l"

    def call : Int32?
      stdout.puts level
      0
    end
  end

  class Tree < Faceplate::Command
    subcommand CountRoot, as: "nested"
    subcommand SwitchLeaf, as: "one"
    subcommand SwitchLeaf, as: "two"
    subcommand OtherLeaf, as: "three"
  end
end

describe "environment visibility during errors" do
  it "shows env values in on_error after argv conversion fails, without masking the argv error" do
    env = {"PORT" => "443", "REGION" => "prod", "TAGS" => "a,b", "RETRIES" => "invalid"}
    result = Faceplate::TestRunner.run(CompatibilitySpec::Settings, %w[--port bad --dump], env)
    result.exit_code.should eq 2
    result.stdout.should eq "prod:443 a,b 1 Faceplate::ParseError\n"
    result.stderr.should contain "--port"
    result.stderr.should_not contain "RETRIES"
  end

  it "keeps prior argv overrides and fills unvisited fields after a syntax error" do
    env = {"REGION" => "prod", "TAGS" => "a,b", "RETRIES" => "4"}
    result = Faceplate::TestRunner.run(CompatibilitySpec::Settings, %w[--region dev --tags c --unknown --retries 9], env)
    result.exit_code.should eq 2
    result.stdout.should eq "dev:80 c 4 Faceplate::ParseError\n"
    result.stderr.should contain "--unknown"
  end

  it "still applies later bindings and reports the first invalid env field" do
    env = {"PORT" => "bad", "REGION" => "prod", "TAGS" => "a,b", "RETRIES" => "bad"}
    result = Faceplate::TestRunner.run(CompatibilitySpec::Settings, ["--dump"], env)
    result.exit_code.should eq 2
    result.stdout.should eq "prod:80 a,b 1 Faceplate::ParseError\n"
    result.stderr.should contain "PORT"
    result.stderr.should_not contain "RETRIES"
    expect_raises(Faceplate::ParseError, /PORT/) { CompatibilitySpec::Settings.parse([] of String, env) }
  end

  it "does not recover hook state for parse-only failures or reparse env after validation" do
    CompatibilitySpec::CustomValue.reads = 0
    expect_raises(Faceplate::ParseError) do
      CompatibilitySpec::CustomEnv.parse(%w[--port bad], {"TOKEN" => "unused"})
    end
    CompatibilitySpec::CustomValue.reads.should eq 0
    result = Faceplate::TestRunner.run(CompatibilitySpec::CustomEnv, %w[--port 0], {"TOKEN" => "read"})
    result.exit_code.should eq 2
    CompatibilitySpec::CustomValue.reads.should eq 1
  end

  it "keeps the original argv failure if an env parser raises a sentinel during recovery" do
    env = {"TOKEN" => "stop", "REGION" => "prod"}
    result = Faceplate::TestRunner.run(CompatibilitySpec::CustomEnv, %w[--port bad], env)
    result.exit_code.should eq 2
    result.stderr.should contain "--port"
    result.stdout.should eq "prod\n"
    Faceplate::TestRunner.run(CompatibilitySpec::CustomEnv, [] of String, env).exit_code.should eq 9
  end

  it "does not expose partial changes from malformed short clusters" do
    %w[-tvZ -tvv5 -tvv=5 -vt=bad -v-].each do |cluster|
      result = Faceplate::TestRunner.run(CompatibilitySpec::Cluster, [cluster], {"COUNT" => "3"})
      result.exit_code.should eq 2
      result.stdout.should eq "3:false\n"
      result = Faceplate::TestRunner.run(CompatibilitySpec::Cluster, ["-v", cluster], {"COUNT" => "3"})
      result.exit_code.should eq 2
      result.stdout.should eq "1:false\n"
    end
  end

  it "runs either action spelling once with injected IO and populated values on valid input" do
    %w[-d --dump].each do |flag|
      result = Faceplate::TestRunner.run(CompatibilitySpec::Settings, [flag, "--port=443"], {"REGION" => "prod"})
      result.exit_code.should eq 0
      result.stdout.should eq "prod:443\n"
      result.stderr.should be_empty
    end
  end
end

describe "generator priority" do
  it "prefers inherited generators regardless of argv order or renamed flags" do
    [%w[--markdown --generate-man], %w[--generate-man --markdown], %w[--generate-completion bash --markdown]].each do |argv|
      result = Faceplate::TestRunner.run(CompatibilitySpec::InheritedGenerators, argv)
      result.exit_code.should eq 0
      result.stdout.should start_with("# inherited-generators")
    end
  end

  it "uses the last value of each generator switch before choosing a winner" do
    result = Faceplate::TestRunner.run(CompatibilitySpec::InheritedGenerators, %w[--markdown --generate-man --markdown=false])
    result.exit_code.should eq 0
    result.stdout.should start_with(".TH ")
    result = Faceplate::TestRunner.run(CompatibilitySpec::InheritedGenerators, %w[--markdown --markdown=false])
    result.stdout.should eq "called\n"
  end

  it "reports an empty completion shell without echoing a positional" do
    result = Faceplate::TestRunner.run(CompatibilitySpec::LocalGenerators, %w[--generate-completion= private-value])
    result.exit_code.should eq 2
    result.stderr.should contain "requires a shell"
    result.stderr.should_not contain "private-value"
  end

  it "orders generators on the same class by completion, man, then docs" do
    app = CompatibilitySpec::LocalGenerators
    Faceplate::TestRunner.run(app, %w[--generate-docs --generate-man]).stdout.should start_with(".TH ")
    completion = Faceplate::TestRunner.run(app, %w[--generate-completion bash])
    completion.exit_code.should eq 0
    Faceplate::TestRunner.run(app, %w[--generate-docs --generate-man --generate-completion bash]).stdout.should eq completion.stdout
  end
end

describe "option scope across commands" do
  it "rejects a count flag used as a child switch before the verb in both APIs" do
    %w[-v -vv --verbose].each do |flag|
      argv = [flag, "child"]
      result = Faceplate::TestRunner.run(CompatibilitySpec::CountRoot, argv)
      result.exit_code.should eq 2
      result.stdout.should be_empty
      result.stderr.should contain "option of"
      expect_raises(Faceplate::ParseError) { CompatibilitySpec::CountRoot.parse(argv) }
    end
    Faceplate::TestRunner.run(CompatibilitySpec::CountRoot, %w[-vv]).stdout.should eq "2\n"
    Faceplate::TestRunner.run(CompatibilitySpec::CountRoot, %w[child -v]).stdout.should start_with("true")
  end

  it "rejects misplaced descendant options at every depth, including shared and renamed mounts" do
    tree = CompatibilitySpec::Tree
    [%w[one], %w[two], %w[three], %w[nested child]].each do |path|
      %w[--level -l].each do |flag|
        argv = [flag, "private-value"] + path
        expect_raises(Faceplate::ParseError) { Faceplate::Parser::Dispatcher.new(tree, argv).resolve }
        result = Faceplate::TestRunner.run(tree, argv)
        result.exit_code.should eq 2
        result.stderr.should contain flag
        result.stderr.should_not contain "private-value"
        result.stdout.should be_empty
        valid = Faceplate::TestRunner.run(tree, path + [flag, "ok"])
        valid.exit_code.should eq 0
        valid.stdout.should contain "ok"
      end
    end
  end

  it "rejects lone descendant flags, unknown options and unknown commands without executing a leaf" do
    %w[--level -l --bogus bogus].each do |word|
      result = Faceplate::TestRunner.run(CompatibilitySpec::Tree, [word])
      result.exit_code.should eq 2
      result.stderr.should contain word
      result.stdout.should be_empty
    end
  end
end
