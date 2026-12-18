require "../spec_helper"

module RequiredFieldsSpec
  class RequiredOption < Faceplate::Command
    option name : String, description: "Name to greet"

    def call : Int32?
      0
    end
  end

  class RequiredArgument < Faceplate::Command
    argument target : String, description: "Build target"

    def call : Int32?
      0
    end
  end

  class OptionalField < Faceplate::Command
    option label : String?, description: "Optional label"

    def call : Int32?
      0
    end
  end

  class DefaultedField < Faceplate::Command
    option count : Int32 = 5

    def call : Int32?
      0
    end
  end

  class ArrayField < Faceplate::Command
    option tags : Array(String)

    def call : Int32?
      0
    end
  end

  class RequiredLongLabel < Faceplate::Command
    option endpoint : String, long: "url"

    def call : Int32?
      stdout.puts endpoint
      0
    end
  end

  class RequiredArgValueName < Faceplate::Command
    argument name : String, value_name: "USERNAME"

    def call : Int32?
      stdout.puts name
      0
    end
  end

  class GetterOverload < Faceplate::Command
    option foo : String

    def foo(prefix : String) : String
      "#{prefix}#{foo}"
    end

    def call : Int32?
      stdout.puts "foo=#{@foo}"
      0
    end
  end

  class PrematureRead < Faceplate::Command
    option name : String, short: "n"
    @derived : String = ""

    def initialize
      @derived = name
    end

    def call : Int32?
      0
    end
  end

  class HiddenEnvRequired < Faceplate::Command
    option token : String, env: "API_TOKEN", hidden: true

    def call : Int32?
      0
    end
  end

  class SeveralRequired < Faceplate::Command
    option token : String, env: "SEVERAL_TOKEN"
    option name : String
    argument target : String

    def call : Int32?
      0
    end
  end

  class InheritedRequiredBase < Faceplate::Command
    option base_name : String

    def call : Int32?
      0
    end
  end

  class InheritedRequiredLeaf < InheritedRequiredBase
    option leaf_name : String
  end

  class ActionReadsRequired < Faceplate::Command
    option cfg : String
    action :dump, flag: "--dump" do
      stdout.puts cfg
    end

    def call : Int32?
      0
    end
  end

  class ActionReadsEnvRequired < Faceplate::Command
    option cfg : String, env: "APP_CFG"
    action :dump, flag: "--dump" do
      stdout.puts cfg
    end

    def call : Int32?
      0
    end
  end
end

private def run(klass, argv, env = {} of String => String)
  Faceplate::TestRunner.run(klass, argv, env: env)
end

describe "required-field enforcement" do
  describe "non-nilable option without default" do
    it "fails fast when no source set the field, even if `call` never reads it" do
      result = run(RequiredFieldsSpec::RequiredOption, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "required"
      result.stderr.should contain "name"
    end

    it "passes when the field is set via argv" do
      result = run(RequiredFieldsSpec::RequiredOption, ["--name", "alice"])
      result.success?.should be_true
    end
  end

  describe "non-nilable argument without default" do
    it "fails fast when no positional was given" do
      result = run(RequiredFieldsSpec::RequiredArgument, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "required"
      result.stderr.should contain "<TARGET>"
    end

    it "passes when the positional is provided" do
      result = run(RequiredFieldsSpec::RequiredArgument, ["main"])
      result.success?.should be_true
    end
  end

  describe "non-required fields don't trigger the check" do
    it "T? (optional) passes with nothing set" do
      result = run(RequiredFieldsSpec::OptionalField, [] of String)
      result.success?.should be_true
    end

    it "field with default passes with nothing set" do
      result = run(RequiredFieldsSpec::DefaultedField, [] of String)
      result.success?.should be_true
    end

    it "Array(T) passes with nothing set (defaults to [])" do
      result = run(RequiredFieldsSpec::ArrayField, [] of String)
      result.success?.should be_true
    end
  end

  describe "--help short-circuits required-field check" do
    it "`--help` works even when required fields are unset" do
      result = run(RequiredFieldsSpec::RequiredOption, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Usage:"
    end
  end

  describe "labels" do
    it "required option labels honor long overrides" do
      result = run(RequiredFieldsSpec::RequiredLongLabel, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "--url"
      result.stderr.should_not contain "--endpoint"
    end

    it "required argument labels honor value names" do
      result = run(RequiredFieldsSpec::RequiredArgValueName, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "<USERNAME>"
      result.stderr.should_not contain "`name`"
    end

    it "names the env var for a hidden env-only required option" do
      result = run(RequiredFieldsSpec::HiddenEnvRequired, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "$API_TOKEN"
    end

    it "satisfies the hidden env-only option from the environment" do
      result = run(RequiredFieldsSpec::HiddenEnvRequired, [] of String, {"API_TOKEN" => "secret"})
      result.success?.should be_true
    end
  end

  describe "multiple missing fields" do
    it "reports the first missing field in declaration order" do
      run(RequiredFieldsSpec::SeveralRequired, [] of String).stderr.should contain "missing required option `--token` (or set $SEVERAL_TOKEN)"
      run(RequiredFieldsSpec::SeveralRequired, ["--token", "t"]).stderr.should contain "missing required option `--name`\n"
      run(RequiredFieldsSpec::SeveralRequired, ["--name", "n"], {"SEVERAL_TOKEN" => "t"}).stderr.should contain "missing required argument `<TARGET>`\n"
    end

    it "reports an inherited required field before the subclass's own" do
      result = run(RequiredFieldsSpec::InheritedRequiredLeaf, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "missing required option `--base-name`"
      result.stderr.should_not contain "--leaf-name"
    end
  end

  describe "source state" do
    it "does not let a getter overload satisfy a missing required field" do
      RequiredFieldsSpec::GetterOverload.parse(%w[--foo ok]).foo("got: ").should eq "got: ok"
      result = run(RequiredFieldsSpec::GetterOverload, [] of String)
      result.exit_code.should_not eq 0
      result.stderr.should contain "missing required"
      result.stderr.should contain "--foo"
    end

    it "distinguishes a premature read from a missing field" do
      result = run(RequiredFieldsSpec::PrematureRead, ["--name=zed"])
      result.exit_code.should eq 2
      result.stderr.should contain "was read before argv/env population"
      result.stderr.should_not contain "was not set"
    end

    it "reports a required field a user action reads as missing, not a premature read" do
      result = run(RequiredFieldsSpec::ActionReadsRequired, ["--dump"])
      result.exit_code.should eq 2
      result.stderr.should contain "missing required"
      result.stderr.should contain "--cfg"
      result.stderr.should_not contain "was read before"
    end

    it "carries the env hint when an action reads an unset env-backed required field" do
      result = run(RequiredFieldsSpec::ActionReadsEnvRequired, ["--dump"])
      result.exit_code.should eq 2
      result.stderr.should contain "missing required"
      result.stderr.should contain "$APP_CFG"
    end
  end
end
