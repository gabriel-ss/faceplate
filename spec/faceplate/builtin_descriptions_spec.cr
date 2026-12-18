require "../spec_helper"

module BuiltinDescriptionsSpec
  module Shared
    VERSION_TEXT = "Show current version"

    abstract class Base < Faceplate::Command
      version "2.1.0"
      builtin_version short: "v", description: VERSION_TEXT
      builtin_help description: "Display usage"
    end
  end

  class Leaf < Shared::Base
    VERSION_TEXT = "wrong scope"
    option token : String

    def call : Int32?
      0
    end
  end

  class Root < Shared::Base
    class_property text = "Generate commands"
    builtin_version subcommand: "release"
    builtin_completion description: text
    builtin_docs description: "Render the manual"
    builtin_man flag: false, subcommand: "manual", description: "Print roff"
    subcommand Leaf, as: "run"
  end

  class Standalone < Faceplate::Command
    builtin_version description: "Display build information"
    builtin_version short: "v"
    builtin_docs description: "Show markdown", subcommand: "guide"
  end

  class Other < Faceplate::Command
    builtin_man flag: false, subcommand: "manual"
  end

  class Hybrid < Faceplate::Command
    class_property lookups = 0
    builtin_version description: next_label, subcommand: "build"

    def self.next_label : String
      self.lookups += 1
      "Release #{lookups}"
    end
  end
end

describe "builtin descriptions" do
  it "retains the flag order, early execution and lexical scope on inherited declarations" do
    app = BuiltinDescriptionsSpec::Leaf
    app.schema.actions.map(&.description).should eq ["Display usage", "Show current version"]
    app.schema.actions.all?(&.builtin?).should be_true
    app.schema.actions.all?(&.early?).should be_true
    help = Faceplate::TestRunner.run(app, ["--help"]).stdout
    help.should contain "-v, --version"
    help.should contain "Show current version"
    result = Faceplate::TestRunner.run(app, ["-v"])
    result.exit_code.should eq 0
    result.stdout.should eq "2.1.0\n"
  end

  it "preserves incremental settings and includes custom text in every presentation" do
    app = BuiltinDescriptionsSpec::Standalone
    app.schema.find_action_by_short('v').not_nil!.description.should eq "Display build information"
    app.schema.find_subcommand("guide").not_nil!.description.should eq "Show markdown"
    app.schema.find_by_long("generate-docs").not_nil!.description.should eq "Show markdown"
    Faceplate::Generators::Docs.render(app).should contain "Display build information"
    Faceplate::Generators::Man.render(app).should contain "Display build information"
  end

  it "keeps descriptions local to the registering command, including verb-only builtins" do
    app = BuiltinDescriptionsSpec::Root
    app.schema.find_subcommand("manual").not_nil!.description.should eq "Print roff"
    app.schema.find_subcommand("release").not_nil!.description.should eq "Show current version"
    app.schema.find_by_long("generate-docs").not_nil!.description.should eq "Render the manual"
    BuiltinDescriptionsSpec::Other.schema.find_subcommand("manual").not_nil!.description.should eq "Generate man page (roff)"
    Faceplate::TestRunner.run(app, ["manual"]).stdout.should start_with(".TH ")
    Faceplate::TestRunner.run(app, ["release"]).stdout.should eq "2.1.0\n"
  end

  it "evaluates the same description once when the builtin has both a flag and a verb" do
    app = BuiltinDescriptionsSpec::Hybrid
    schema = app.schema
    schema.find_action_by_flag("version").not_nil!.description.should eq "Release 1"
    schema.find_subcommand("build").not_nil!.description.should eq "Release 1"
    app.lookups.should eq 1
  end

  it "uses cached runtime text for generator flags and completion candidates" do
    app = BuiltinDescriptionsSpec::Root
    app.schema.find_by_long("generate-completion").not_nil!.description.should eq "Generate commands"
    app.text = "Changed"
    flags = Faceplate::TestRunner.run(app, %w[__faceplate_complete -- --])
    flags.stdout.should contain "--generate-completion\tGenerate commands\n"
    flags.stdout.should contain "--version\tShow current version\n"
    verbs = Faceplate::TestRunner.run(app, ["__faceplate_complete", "--", ""])
    verbs.stdout.should contain "manual\tPrint roff\n"
  ensure
    BuiltinDescriptionsSpec::Root.text = "Generate commands"
  end
end
