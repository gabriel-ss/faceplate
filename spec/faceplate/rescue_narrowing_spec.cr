require "../spec_helper"

module RescueNarrowingSpec
  class NetworkError < Exception
  end

  struct Remote
    include Faceplate::Parsable

    getter id : Int32

    def initialize(@id : Int32)
    end

    def self.parse(raw : String) : self
      raise NetworkError.new("registry unreachable: #{raw}") if raw == "fail"
      new(raw.to_i)
    end
  end

  class App < Faceplate::Command
    option remote : Remote = Remote.new(0), description: "Remote target"

    def call : Int32?
      0
    end
  end

  class BoolApp < Faceplate::Command
    option color : Bool = true, description: "Use color"
    argument count : Int32 = 0, description: "Count"

    def call : Int32?
      0
    end
  end

  class UriApp < Faceplate::Command
    option endpoint : URI? = nil, description: "Endpoint"

    def call : Int32?
      0
    end
  end

  class TimeApp < Faceplate::Command
    option at : Time? = nil, description: "Timestamp"

    def call : Int32?
      0
    end
  end

  struct VerboseRemote
    include Faceplate::Parsable
    property value : String

    def initialize(@value : String)
    end

    def self.parse(raw : String) : self
      raise ArgumentError.new("file not found: #{raw}") if raw.starts_with?('/')
      new(raw)
    end
  end

  class VerboseApp < Faceplate::Command
    option file : VerboseRemote?

    def call : Int32?
      0
    end
  end

  class SilentError < Exception
  end

  struct EnvSilent
    include Faceplate::Parsable
    getter value : String

    def initialize(@value : String)
    end

    def self.parse(raw : String) : self
      raise SilentError.new
    end
  end

  class EnvSilentApp < Faceplate::Command
    option token : EnvSilent?, env: "RESCUE_ENV_SILENT"

    def call : Int32?
      0
    end
  end

  struct EnvExiter
    include Faceplate::Parsable
    getter value : String

    def initialize(@value : String)
    end

    def self.parse(raw : String) : self
      raise ::Faceplate::Exit.new(3)
    end
  end

  class EnvExitApp < Faceplate::Command
    option token : EnvExiter?, env: "RESCUE_ENV_EXIT"

    def call : Int32?
      0
    end
  end

  struct ForgeParser
    include Faceplate::Parsable
    getter value : String

    def initialize(@value : String)
    end

    def self.parse(raw : String) : self
      raise ::Faceplate::ParseError.new("rejected #{raw}")
    end
  end

  class ForgeApp < Faceplate::Command
    option token : ForgeParser?
    option env_token : ForgeParser?, env: "RESCUE_ENV_FORGE"

    def call : Int32?
      0
    end
  end

  class ForgeError < Exception
  end

  struct EnvBlanketForge
    include Faceplate::Parsable
    getter value : String

    def initialize(@value : String)
    end

    def self.parse(raw : String) : self
      raise ForgeError.new("boom\nerror: forged")
    end
  end

  class EnvBlanketApp < Faceplate::Command
    option token : EnvBlanketForge?, env: "RESCUE_ENV_BLANKET"

    def call : Int32?
      0
    end
  end

  class ForgeValidatorApp < Faceplate::Command
    option mode : String? do
      validate { |v| "rejected value #{v}" }
    end

    def call : Int32?
      0
    end
  end

  class ForgeActionApp < Faceplate::Command
    action :boom, flag: "--boom" do
      raise ::Faceplate::ParseError.new("boom\nerror: forged")
    end

    def call : Int32?
      0
    end
  end
end

describe "narrowed __faceplate_set rescue" do
  it "wraps Crystal stdlib parse errors as `invalid value for ...`" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::App,
      ["--remote", "not-an-integer"]
    )
    result.exit_code.should eq 2
    result.stderr.should contain "invalid value for `--remote`"
  end

  it "shows the RFC 3339 hint for a malformed timestamp" do
    result = Faceplate::TestRunner.run(RescueNarrowingSpec::TimeApp, ["--at", "not-a-time"])
    result.exit_code.should eq 2
    result.stderr.should contain "expected an RFC 3339 timestamp"
  end

  it "shows the RFC 3339 hint for an OUT-OF-RANGE timestamp" do
    result = Faceplate::TestRunner.run(RescueNarrowingSpec::TimeApp, ["--at", "2020-13-45T99:99:99Z"])
    result.exit_code.should eq 2
    result.stderr.should contain "expected an RFC 3339 timestamp"
  end

  it "enriches Types.parse ParseErrors with the OPTION field label" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::BoolApp,
      ["--color=neither"]
    )
    result.exit_code.should eq 2
    result.stderr.should contain "--color"
    result.stderr.should contain "invalid boolean"
  end

  it "enriches Types.parse ParseErrors with the ARGUMENT field label" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::BoolApp,
      ["not-an-int"]
    )
    result.exit_code.should eq 2
    result.stderr.should contain "<COUNT>"
    result.stderr.should_not contain "--count"
  end

  it "wraps URI::Error from URI.parse with the field label" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::UriApp,
      ["--endpoint=http://example.com:badport"]
    )
    result.exit_code.should eq 2
    result.stderr.should contain "--endpoint"
    result.stderr.should contain "invalid value"
  end

  it "custom user exceptions aren't wrapped as `invalid value` ParseErrors" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::App,
      ["--remote", "fail"]
    )
    result.exit_code.should eq 1
    result.stderr.should contain "registry unreachable: fail"
    result.stderr.should_not contain "invalid value"
  end

  it "preserves ArgumentError messages from user parsers" do
    result = Faceplate::TestRunner.run(RescueNarrowingSpec::VerboseApp, ["--file", "/nonexistent"])
    result.exit_code.should_not eq 0
    result.stderr.should contain "file not found: /nonexistent"
  end

  it "env-source wrap falls back to the exception class name for a nil message" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::EnvSilentApp,
      [] of String,
      env: {"RESCUE_ENV_SILENT" => "anything"}
    )
    result.exit_code.should_not eq 0
    result.stderr.should contain "RESCUE_ENV_SILENT"
    result.stderr.should contain "SilentError"
  end

  it "lets a control-flow Sentinel from an env-bound Parsable propagate" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::EnvExitApp,
      [] of String,
      env: {"RESCUE_ENV_EXIT" => "anything"}
    )
    result.exit_code.should eq 3
  end

  it "flattens control chars in a user ParseError message from argv" do
    result = Faceplate::TestRunner.run(RescueNarrowingSpec::ForgeApp, ["--token", "x\nerror: forged"])
    result.exit_code.should eq 2
    result.stderr.lines.size.should eq 1
    result.stderr.should_not contain "\nerror:"
  end

  it "flattens control chars in a user ParseError message from env" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::ForgeApp, [] of String,
      env: {"RESCUE_ENV_FORGE" => "y\nerror: forged"})
    result.exit_code.should eq 2
    result.stderr.lines.size.should eq 1
    result.stderr.should_not contain "\nerror:"
  end

  it "flattens control chars in the env blanket-rescue message" do
    result = Faceplate::TestRunner.run(
      RescueNarrowingSpec::EnvBlanketApp, [] of String,
      env: {"RESCUE_ENV_BLANKET" => "anything"})
    result.exit_code.should eq 2
    result.stderr.lines.size.should eq 1
    result.stderr.should_not contain "\nerror:"
  end

  it "flattens control chars in a validator's echoed-value message" do
    result = Faceplate::TestRunner.run(RescueNarrowingSpec::ForgeValidatorApp, ["--mode", "bad\nerror: forged"])
    result.exit_code.should eq 2
    result.stderr.lines.size.should eq 1
    result.stderr.should_not contain "\nerror:"
  end

  it "flattens control chars in a ParseError raised from an action body" do
    result = Faceplate::TestRunner.run(RescueNarrowingSpec::ForgeActionApp, ["--boom"])
    result.exit_code.should eq 2
    result.stderr.lines.size.should eq 1
    result.stderr.should_not contain "\nerror:"
  end
end
