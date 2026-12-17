require "../spec_helper"

module ValidateSpec
  class PortCmd < Faceplate::Command
    option port : Int32 = 8080 do
      short "p"
      validate { |v| (1..65535).includes?(v) || "port #{v} out of range" }
    end

    def call : Int32?
      0
    end
  end

  class BoolReturn < Faceplate::Command
    option count : Int32 = 5 do
      validate { |v| v > 0 }
    end

    def call : Int32?
      0
    end
  end

  class ArgValidate < Faceplate::Command
    argument name : String do
      validate { |v| v.size > 0 || "name cannot be empty" }
    end

    def call : Int32?
      0
    end
  end

  class FlagValidate < Faceplate::Command
    flag yes do
      validate { |v| !v || "the --yes flag is dangerous, refusing" }
    end

    def call : Int32?
      0
    end
  end

  class DefaultsAreValidated < Faceplate::Command
    option port : Int32 = 99999 do
      validate { |v| v < 65536 || "port too high: #{v}" }
    end

    def call : Int32?
      0
    end
  end

  class NoValidator < Faceplate::Command
    option n : Int32 = 1

    def call : Int32?
      0
    end
  end

  class LongOverride < Faceplate::Command
    option endpoint : String = "http://x" do
      long "url"
      validate { |v| v.starts_with?("https") || "must be https" }
    end

    def call : Int32?
      0
    end
  end

  class ReturnFalse < Faceplate::Command
    option port : Int32 = 100 do
      validate { |_v| return false }
    end

    def call : Int32?
      0
    end
  end

  class ResultArgValidator < Faceplate::Command
    option n : Int32 = 0 do
      validate { |result| result > 3 || "n must be > 3" }
    end

    def call : Int32?
      0
    end
  end

  class ValueFieldSelfValidate < Faceplate::Command
    option value : String = "" do
      validate { value.size > 2 || "value too short" }
    end

    def call : Int32?
      0
    end
  end
end

private def run(klass, argv, env = {} of String => String, stdin = IO::Memory.new)
  Faceplate::TestRunner.run(klass, argv, env: env, stdin: stdin)
end

describe "inline validators" do
  describe "String-returning validators" do
    it "passes when the predicate is true" do
      result = run(ValidateSpec::PortCmd, ["--port", "9000"])
      result.success?.should be_true
    end

    it "rejects with the returned message" do
      result = run(ValidateSpec::PortCmd, ["--port", "70000"])
      result.exit_code.should eq 2
      result.stderr.should contain "--port"
      result.stderr.should contain "70000 out of range"
    end

    it "works through the short flag too" do
      result = run(ValidateSpec::PortCmd, ["-p", "100000"])
      result.exit_code.should eq 2
      result.stderr.should contain "out of range"
    end
  end

  describe "Bool-returning validators" do
    it "passes on true" do
      result = run(ValidateSpec::BoolReturn, ["--count", "3"])
      result.success?.should be_true
    end

    it "rejects with a generic message on false" do
      result = run(ValidateSpec::BoolReturn, ["--count", "-5"])
      result.exit_code.should eq 2
      result.stderr.should contain "validation failed for `--count`"
    end
  end

  describe "labels honor `long:` overrides" do
    it "validator error uses the configured long, not the ivar name" do
      result = run(ValidateSpec::LongOverride, ["--url=http://insecure"])
      result.exit_code.should eq 2
      result.stderr.should contain "--url"
      result.stderr.should_not contain "--endpoint"
    end
  end

  describe "argument validators" do
    it "rejects with 'argument <NAME>:' prefix using the value_name" do
      result = run(ValidateSpec::ArgValidate, [""])
      result.exit_code.should eq 2
      result.stderr.should contain "argument `<NAME>`"
      result.stderr.should contain "name cannot be empty"
    end

    it "passes on valid argument" do
      result = run(ValidateSpec::ArgValidate, ["alice"])
      result.success?.should be_true
    end
  end

  describe "flag validators" do
    it "fires when the flag is set" do
      result = run(ValidateSpec::FlagValidate, ["--yes"])
      result.exit_code.should eq 2
      result.stderr.should contain "--yes"
    end

    it "stays quiet when the flag is unset" do
      result = run(ValidateSpec::FlagValidate, [] of String)
      result.success?.should be_true
    end
  end

  describe "defaults are also validated" do
    it "catches bad declared defaults at runtime" do
      result = run(ValidateSpec::DefaultsAreValidated, [] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "port too high: 99999"
    end
  end

  describe "no validator declared" do
    it "leaves the field alone" do
      result = run(ValidateSpec::NoValidator, ["--n", "42"])
      result.success?.should be_true
    end
  end

  describe "validator return contract" do
    it "treats return false inside validate as validation failure" do
      result = run(ValidateSpec::ReturnFalse, [] of String)
      result.exit_code.should_not eq 0
      result.stderr.should contain "validation failed"
    end
  end

  describe "validator argument naming" do
    it "accepts a validator argument named `result`" do
      result = run(ValidateSpec::ResultArgValidator, ["--n", "5"])
      result.success?.should be_true
    end

    it "still enforces the predicate when the argument is named `result`" do
      result = run(ValidateSpec::ResultArgValidator, ["--n", "2"])
      result.exit_code.should eq 2
      result.stderr.should contain "n must be > 3"
    end
  end

  describe "zero-arg validate on a field named `value`" do
    it "binds `value` to the field itself and enforces the predicate" do
      result = run(ValidateSpec::ValueFieldSelfValidate, ["--value", "ab"])
      result.exit_code.should eq 2
      result.stderr.should contain "value too short"
    end

    it "passes when the field-named-`value` predicate holds" do
      result = run(ValidateSpec::ValueFieldSelfValidate, ["--value", "abcd"])
      result.success?.should be_true
    end
  end
end
