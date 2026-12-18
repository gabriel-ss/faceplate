require "../spec_helper"

PRESENTATION_LABEL = "global"

module PresentationSpec
  module Nested
    PRESENTATION_LABEL = "nested"
    VERSION            = "2.3.4"

    abstract class Base < Faceplate::Command
      version VERSION
      option profile : String = "auto", description: PRESENTATION_LABEL,
        value_name: PRESENTATION_LABEL.upcase, default_desc: "#{PRESENTATION_LABEL} profile"

      action :preview, flag: "preview", description: PRESENTATION_LABEL, early: true do |ctx|
        ctx.stdout.puts ctx.schema.command_name
      end

      example "app --preview", PRESENTATION_LABEL
      example "app", "#{PRESENTATION_LABEL} example"
    end
  end

  class App < Nested::Base
    PRESENTATION_LABEL = "child"
    VERSION            = "child version"

    flag quiet, description: PRESENTATION_LABEL, default_desc: "off"
    example "app --quiet", PRESENTATION_LABEL
  end

  class Lookup < Faceplate::Command
    class_property text = "initial"

    option port : Int32 = 80, description: text
    action :show, flag: "show", description: text do
    end
    example "lookup --show", text
  end

  class Lazy < Faceplate::Command
    class_property loads = 0
    class_property instances = 0

    option config : String = Lazy.load_config, default_desc: "from disk"
    option token : String = "secret", default_desc: false
    option jobs : Int32 = 3
    flag verbose do
      default_desc false
    end
    argument file : String = "input.txt" do
      default_desc "standard\ninput"
    end

    def self.load_config : String
      self.loads += 1
      "config"
    end

    def initialize
      Lazy.instances += 1
    end
  end

  enum Mode
    Fast
    Safe
  end

  class Labels < Faceplate::Command
    builtin_completion

    option mode : Mode = :fast, value_name: "profile".upcase
    argument files : Array(String) do
      value_name "file".upcase
      validate { |files| !files.empty? || "supply files" }
    end
  end

  class BadVersion < Faceplate::Command
    class_property text = ""
    version text
  end

  class BadLabel < Faceplate::Command
    class_property text = ""
    option host : String?, value_name: text
  end
end

describe "declaration-site presentation" do
  it "resolves inherited metadata in the declaring scope and keeps examples in order" do
    schema = PresentationSpec::App.schema
    schema.version.should eq "2.3.4"
    profile = schema.find_by_name("profile").not_nil!
    profile.description.should eq "nested"
    profile.value_name.should eq "NESTED"
    profile.default_desc.should eq "nested profile"
    schema.find_by_name("quiet").not_nil!.default_desc.should eq "off"
    action = schema.find_action_by_flag("preview").not_nil!
    action.description.should eq "nested"
    action.early?.should be_true
    action.builtin?.should be_false
    schema.find_action_by_flag("help").not_nil!.builtin?.should be_true
    schema.examples.map(&.description).should eq ["nested", "nested example", "child"]
    Faceplate::TestRunner.run(PresentationSpec::App, ["--preview"]).stdout.should eq "app\n"
  end

  it "evaluates lookups when building the schema and caches their results" do
    PresentationSpec::Lookup.text = "  "
    schema = PresentationSpec::Lookup.schema
    schema.find_by_name("port").not_nil!.description.should be_nil
    schema.find_action_by_flag("show").not_nil!.description.should be_nil
    schema.examples.first.description.should be_nil
    PresentationSpec::Lookup.text = "changed"
    PresentationSpec::Lookup.schema.find_by_name("port").not_nil!.description.should be_nil
  end

  it "overrides, suppresses and infers defaults without constructing the command" do
    result = Faceplate::TestRunner.run(PresentationSpec::Lazy, ["--help"])
    result.success?.should be_true
    result.stdout.should contain "[default: from disk]"
    result.stdout.should contain "[default: standard input]"
    result.stdout.should contain "[default: 3]"
    docs = Faceplate::Generators::Docs.render(PresentationSpec::Lazy)
    man = Faceplate::Generators::Man.render(PresentationSpec::Lazy)
    docs.should contain "(default: `from disk`)"
    docs.should contain "(default: `standard input`)"
    man.should contain "(default: from disk)"
    man.should contain "Default: standard input"
    {result.stdout, docs, man}.each do |output|
      output.should_not contain "secret"
      output.should_not contain "input.txt"
    end
    PresentationSpec::Lazy.instances.should eq 0
    PresentationSpec::Lazy.loads.should eq 0
    PresentationSpec::Lazy.schema.find_by_name("token").not_nil!.has_default?.should be_true
  end

  it "uses the displayed argument label for validation errors" do
    expect_raises(Faceplate::ParseError, "argument `<FILE...>`: supply files") do
      PresentationSpec::Labels.parse([] of String)
    end
  end

  it "renders an explicit placeholder instead of enum values but retains parsing and completion" do
    PresentationSpec::Labels.format_help.should contain "--mode=PROFILE"
    Faceplate::Generators::Docs.render(PresentationSpec::Labels).should contain "`--mode=PROFILE`"
    Faceplate::Generators::Man.render(PresentationSpec::Labels).should contain "\\-\\-mode=PROFILE"
    expect_raises(Faceplate::ParseError, "expected one of: fast, safe") do
      PresentationSpec::Labels.parse(["--mode=wrong"])
    end
    result = Faceplate::TestRunner.run(PresentationSpec::Labels, ["__faceplate_complete", "--", "--mode", ""])
    result.stdout.lines.should eq ["fast", "safe"]
  end

  it "rejects unsafe runtime labels and versions before rendering" do
    ["", "bad\nvalue", "x\u009b", "a\"b", "a\\b"].each do |invalid|
      PresentationSpec::BadVersion.text = invalid
      expect_raises(ArgumentError, "`version`") { PresentationSpec::BadVersion.schema }
      PresentationSpec::BadLabel.text = invalid
      expect_raises(ArgumentError, "`value_name:` on field `host`") { PresentationSpec::BadLabel.schema }
    end
    PresentationSpec::BadLabel.text = "\#{unsafe}"
    expect_raises(ArgumentError, "interpolation marker") { PresentationSpec::BadLabel.schema }
  end
end
