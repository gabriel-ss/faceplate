require "../spec_helper"

module HelpTemplateSpec
  class Plain < Faceplate::Command
    description "Plain command"
    option count : Int32 = 1, description: "How many"
    argument name : String, description: "Target name"

    def call : Int32?
      0
    end
  end

  class FullOverride < Faceplate::Command
    description "Full override"
    option count : Int32 = 1

    def self.format_help(schema, path, version = nil) : String
      "COMPLETELY CUSTOM HELP for #{path.join(" ")}\n"
    end

    def call : Int32?
      0
    end
  end

  class UsageOnly < Faceplate::Command
    description "Usage override"
    option count : Int32 = 1, description: "How many"

    def self.format_usage(schema, path) : String
      "MY-USAGE: #{path.join(" ")} <stuff>"
    end

    def call : Int32?
      0
    end
  end

  class NoOptionsSection < Faceplate::Command
    description "Options suppressed"
    option count : Int32 = 1, description: "How many"

    def self.format_options(schema, path) : String?
      nil
    end

    def call : Int32?
      0
    end
  end

  class ChildA < Faceplate::Command
    description "Child A"

    def call : Int32?
      0
    end
  end

  class CustomCommands < Faceplate::Command
    description "Custom commands section"
    subcommand ChildA

    def self.format_commands(schema, path) : String?
      "MY-COMMANDS: " + schema.subcommands.map(&.canonical).join(", ") + "\n"
    end

    def call : Int32?
      0
    end
  end

  class FullSignatureOverride < Faceplate::Command
    def call : Int32?
      0
    end

    def self.format_help(schema : ::Faceplate::Schema, path : Array(String), version : String? = nil) : String
      "CUSTOM HELP"
    end
  end

  class HeaderOverride < Faceplate::Command
    description "Header override"
    option count : Int32 = 1, description: "How many"

    def self.format_header(schema, path, version = nil) : String
      "MY-HEADER: #{path.join(" ")}"
    end

    def call : Int32?
      0
    end
  end

  class LongArgLabel < Faceplate::Command
    description "long arg label"
    argument input : String, value_name: "A-VERY-LONG-VALUE-NAME-INDEED", description: "the description"

    def call : Int32?
      0
    end
  end

  class LongSubLeaf < Faceplate::Command
    description "leaf desc here"

    def call : Int32?
      0
    end
  end

  class LongSubRouter < Faceplate::Command
    description "router"
    subcommand LongSubLeaf, as: "a-really-long-subcommand-name"

    def call : Int32?
      0
    end
  end

  class VersionRoot < Faceplate::Command
    version "9.9.9"

    class VersionLeaf < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand VersionLeaf, as: "leaf"

    def call : Int32?
      0
    end
  end
end

private def run(klass, argv)
  Faceplate::TestRunner.run(klass, argv)
end

describe "customizable help templates" do
  describe "no overrides — default rendering" do
    it "emits header, description, usage, arguments, options sections" do
      result = run(HelpTemplateSpec::Plain, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Plain command"
      result.stdout.should contain "Usage:"
      result.stdout.should contain "Arguments:"
      result.stdout.should contain "Options:"
      result.stdout.should contain "--count"
      result.stdout.should contain "NAME"
    end
  end

  describe "long-label wrapping" do
    it "wraps a long argument label so the description isn't shoved off-screen" do
      lines = run(HelpTemplateSpec::LongArgLabel, ["--help"]).stdout.lines
      args_idx = lines.index! { |l| l.includes?("Arguments:") }
      idx = (args_idx...lines.size).find! { |i| lines[i].includes?("A-VERY-LONG-VALUE-NAME-INDEED") }
      lines[idx].should_not contain "the description"
      lines[idx + 1].should contain "the description"
      lines[idx + 1].should start_with " "
    end

    it "wraps a long subcommand label the same way" do
      lines = run(HelpTemplateSpec::LongSubRouter, ["--help"]).stdout.lines
      idx = lines.index! { |l| l.includes?("a-really-long-subcommand-name") }
      lines[idx].should_not contain "leaf desc here"
      lines[idx + 1].should contain "leaf desc here"
      lines[idx + 1].should start_with " "
    end
  end

  describe "version inheritance in the help header" do
    it "shows the nearest ancestor's version for a subcommand without its own" do
      lines = run(HelpTemplateSpec::VersionRoot, ["leaf", "--help"]).stdout.lines
      lines.first.should contain "9.9.9"
    end
  end

  describe "full `format_help` override" do
    it "replaces the entire help output" do
      result = run(HelpTemplateSpec::FullOverride, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "COMPLETELY CUSTOM HELP"
      result.stdout.should_not contain "Usage:"
      result.stdout.should_not contain "Options:"
    end
  end

  describe "per-section override (format_header)" do
    it "replaces the header via the runtime --help path; other sections fall through" do
      result = run(HelpTemplateSpec::HeaderOverride, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "MY-HEADER"
      result.stdout.should contain "Options:"
      result.stdout.should contain "--count"
    end
  end

  describe "per-section override (format_usage)" do
    it "replaces only the usage line; other sections fall through" do
      result = run(HelpTemplateSpec::UsageOnly, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "MY-USAGE"
      result.stdout.should contain "Usage override"
      result.stdout.should contain "Options:"
      result.stdout.should contain "--count"
      result.stdout.should_not match(/Usage: .* \[OPTIONS\]/)
    end
  end

  describe "per-section override returning nil (suppress section)" do
    it "drops the options section entirely while keeping the rest" do
      result = run(HelpTemplateSpec::NoOptionsSection, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Options suppressed"
      result.stdout.should contain "Usage:"
      result.stdout.should_not contain "Options:"
      result.stdout.should_not contain "--count"
    end
  end

  describe "per-section override (format_commands)" do
    it "replaces the commands listing" do
      result = run(HelpTemplateSpec::CustomCommands, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "MY-COMMANDS: child-a"
      result.stdout.should_not contain "Commands:"
    end
  end

  describe "direct class-method dispatch" do
    it "MyCommand.format_help with defaults uses the class's own schema" do
      out = HelpTemplateSpec::Plain.format_help
      out.should contain "Plain command"
      out.should contain "Usage:"
    end

    it "honors a full format_help override through the no-arg helper" do
      HelpTemplateSpec::FullSignatureOverride.format_help.should eq "CUSTOM HELP"
    end

    it "honors a full format_help override through explicit args" do
      HelpTemplateSpec::FullSignatureOverride.format_help(
        HelpTemplateSpec::FullSignatureOverride.schema,
        ["full-signature"],
      ).should eq "CUSTOM HELP"
    end
  end
end
