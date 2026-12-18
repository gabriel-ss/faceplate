require "../../spec_helper"

module BuiltinsSpec
  class Defaults < Faceplate::Command
    description "Defaults command"
    version "1.0.0"
  end

  class GeneratorsOn < Faceplate::Command
    description "Generators command"
    version "1.0.0"
    builtin_completion
    builtin_man
    builtin_docs
  end

  class ParseOnly < Faceplate::Command
    builtin_completion
    builtin_man
    builtin_docs

    option count : Int32 = 1 do
      validate { |value| value > 0 || "must be positive" }
    end
  end

  class VersionCascadeChild < Faceplate::Command
    description "cascade child"
    builtin_man
    builtin_docs

    def call : Int32?
      0
    end
  end

  class VersionCascadeApp < Faceplate::Command
    description "cascade app"
    version "9.9.9"
    subcommand VersionCascadeChild, as: "kid"

    def call : Int32?
      0
    end
  end

  class Renamed < Faceplate::Command
    description "Renamed command"
    version "1.0.0"
    builtin_help flag: "--gimme-help", short: "-?"
    builtin_completion flag: "--complete-this"
  end

  class FlagDisabled < Faceplate::Command
    description "Flag-disabled command"
    version "1.0.0"
    builtin_help flag: false, short: false, subcommand: "help"
    builtin_version flag: false, subcommand: "version"
    builtin_completion flag: false, subcommand: "completion"
  end

  class HybridChild < Faceplate::Command
  end

  class Hybrid < Faceplate::Command
    description "Hybrid command"
    version "2.5.0"
    builtin_help flag: "--help", short: "-h", subcommand: "help"
    subcommand HybridChild
  end

  class SubcommandOnlyBase < Faceplate::Command
    builtin_help flag: false, short: false, subcommand: "help"
  end

  class SubcommandOnlyChild < SubcommandOnlyBase
    def call : Int32?
      0
    end
  end

  class ReclaimedHelp < Faceplate::Command
    builtin_help flag: false, short: false
    option help : String = "default", description: "User's help"

    def call : Int32?
      stdout.puts "user-help=#{help}"
      0
    end
  end

  class ChainedHelpBuiltins < Faceplate::Command
    builtin_help flag: false
    builtin_help subcommand: "help"

    def call : Int32?
      0
    end
  end

  class ReenabledFlags < Faceplate::Command
    builtin_help short: "?"
    builtin_help flag: false
    builtin_help flag: "usage"
    builtin_version flag: false, short: false
    builtin_version flag: "release"
  end

  class ReclaimedHelpField < Faceplate::Command
    builtin_help flag: false, subcommand: "help"
    option help : String?

    def call : Int32?
      0
    end
  end

  class HelpTakeoverWithSub < Faceplate::Command
    builtin_help subcommand: "help"
    option help : Bool = false, description: "User's help switch"

    def call : Int32?
      stdout.puts "user-help=#{help}"
      0
    end
  end

  class SubOnlyFlagBase < Faceplate::Command
    builtin_help flag: false, subcommand: "help"

    def call : Int32?
      0
    end
  end

  class SubOnlyFlagChild < SubOnlyFlagBase
    builtin_help flag: "--help"

    def call : Int32?
      0
    end
  end

  class AutoFlagBase < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class AddSubOverAutoFlag < AutoFlagBase
    builtin_help subcommand: "help"

    def call : Int32?
      0
    end
  end

  class ExplicitFlagBase < Faceplate::Command
    builtin_help flag: "--help"

    def call : Int32?
      0
    end
  end

  class AddSubOverExplicitFlag < ExplicitFlagBase
    builtin_help subcommand: "help"

    def call : Int32?
      0
    end
  end

  abstract class PartialBuiltinBase < Faceplate::Command
    builtin_help flag: false, short: false, subcommand: "help"
  end

  class PartialBuiltinChild < PartialBuiltinBase
    builtin_help short: false

    def call : Int32?
      0
    end
  end

  class RemappedHelpOption < Faceplate::Command
    option help : String? = nil, long: "topic", description: "help topic"

    def call : Int32?
      stdout.puts "topic=#{help.inspect}"
      0
    end
  end

  abstract class InheritedUserHelpOption < Faceplate::Command
    option help : String? = nil, description: "user help"
  end

  class InheritedUserHelpLeaf < InheritedUserHelpOption
    def call : Int32?
      stdout.puts "help=#{help.inspect}"
      0
    end
  end

  class GeneratorHelpPriority < Faceplate::Command
    builtin_man

    def call : Int32?
      0
    end
  end

  class UserHelpAction < Faceplate::Command
    action :help, flag: "--help", short: "-h", description: "user help action" do
      stdout.puts "user-help-action"
      raise ::Faceplate::Exit.new(0)
    end

    def call : Int32?
      stdout.puts "ran"
      0
    end
  end

  class UserVersionAction < Faceplate::Command
    action :version, flag: "--version", short: "-V" do
      stdout.puts "user-version-action"
      raise ::Faceplate::Exit.new(0)
    end

    def call : Int32?
      stdout.puts "ran"
      0
    end
  end

  class UserHelpActionWithSubcommand < Faceplate::Command
    description "help-action-with-sub"
    builtin_help flag: false, subcommand: "help"

    action :help, flag: "--help", short: "-h" do
      stdout.puts "user-help-action"
      raise ::Faceplate::Exit.new(0)
    end

    def call : Int32?
      0
    end
  end
end

module ActionSpec
  class Dump < Faceplate::Command
    class_property? dumped : Bool = false

    action :dump, flag: "--dump", short: "-d", description: "Dump and exit" do
      Dump.dumped = true
      raise ::Faceplate::Exit.new(0)
    end

    def call : Int32?
      stdout.puts "normal run"
      0
    end
  end

  class BuiltinHost < Faceplate::Command
    def call : Int32?
      stdout.puts "ran"
      0
    end
  end

  class DispatchChild < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class DispatchRoot < Faceplate::Command
    version "1.2.3"
    subcommand DispatchChild, as: "child"
    class_property? fired : Bool = false

    option port : Int32 = 0, env: "ACTION_PORT"

    action :dump, flag: "--dump" do
      DispatchRoot.fired = true
      stdout.puts "dump"
      raise ::Faceplate::Exit.new(0)
    end

    action :log, flag: "--log" do
      DispatchRoot.fired = true
    end

    def call : Int32?
      stdout.puts "call"
      0
    end
  end

  class ShortOnly < Faceplate::Command
    action :short_only, short: "-p", description: "short-only action" do
      raise ::Faceplate::Exit.new(0)
    end

    def call : Int32?
      0
    end
  end

  class PostArgvAction < Faceplate::Command
    class_property dumped_name : String? = nil

    option name : String = "default"

    action :dump, flag: "--dump" do
      PostArgvAction.dumped_name = name
      raise ::Faceplate::Exit.new(0)
    end

    def call : Int32?
      stdout.puts "call=#{name}"
      0
    end
  end

  class DigitShortAction < Faceplate::Command
    class_property? fired : Bool = false

    action :one, short: "-1" do
      DigitShortAction.fired = true
      raise ::Faceplate::Exit.new(0)
    end

    def call : Int32?
      0
    end
  end

  class NoActionInitProbe < Faceplate::Command
    subcommand DispatchChild, as: "child"
    class_property? initialized : Bool = false

    def initialize
      NoActionInitProbe.initialized = true
    end
  end

  class PrescanUserAction < Faceplate::Command
    class_property? dump_fired : Bool = false
    class_property? help_first : Bool = false

    def initialize
      raise "init must not run when --help comes first" if PrescanUserAction.help_first?
    end

    action :dump, flag: "--dump" do
      PrescanUserAction.dump_fired = true
    end

    def call : Int32?
      0
    end
  end
end

private def run(klass, argv, env = {} of String => String)
  Faceplate::TestRunner.run(klass, argv, env: env)
end

describe "builtin_* configuration macros" do
  describe "defaults (no macro calls)" do
    it "auto-declares --help in the schema" do
      action = BuiltinsSpec::Defaults.schema.actions.find { |a| a.flag == "help" }
      action.should_not be_nil
      action.not_nil!.short.should eq "h"
    end

    it "auto-declares --version in the schema" do
      action = BuiltinsSpec::Defaults.schema.actions.find { |a| a.flag == "version" }
      action.should_not be_nil
      action.not_nil!.short.should eq "V"
    end

    it "does NOT auto-declare --generate-completion (opt-in)" do
      BuiltinsSpec::Defaults.schema.find_by_long("generate-completion").should be_nil
    end

    it "--help renders help and exits 0" do
      result = run(BuiltinsSpec::Defaults, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Defaults command"
    end

    it "--version prints the version and exits 0" do
      result = run(BuiltinsSpec::Defaults, ["--version"])
      result.success?.should be_true
      result.stdout.chomp.should eq "1.0.0"
    end

    it "--generate-completion is not recognized" do
      result = run(BuiltinsSpec::Defaults, ["--generate-completion", "bash"])
      result.exit_code.should eq 2
    end
  end

  describe "opt-in generators" do
    it "builtin_completion enables --generate-completion" do
      field = BuiltinsSpec::GeneratorsOn.schema.find_by_long("generate-completion")
      field.should_not be_nil
    end

    it "--generate-completion bash generates a bash script" do
      result = run(BuiltinsSpec::GeneratorsOn, ["--generate-completion", "bash"])
      result.success?.should be_true
      result.stdout.should contain "complete -F"
    end

    it "--generate-man emits a man page" do
      result = run(BuiltinsSpec::GeneratorsOn, ["--generate-man"])
      result.success?.should be_true
      result.stdout.should contain ".TH"
    end

    it "--generate-docs emits Markdown" do
      result = run(BuiltinsSpec::GeneratorsOn, ["--generate-docs"])
      result.success?.should be_true
      result.stdout.should contain "# "
    end

    it "parses user fields without invoking generators or skipping user validators" do
      argv = %w[--generate-completion bash --generate-man --generate-docs --count]
      BuiltinsSpec::ParseOnly.parse(argv + ["2"]).count.should eq 2
      expect_raises(Faceplate::ParseError, /must be positive/) do
        BuiltinsSpec::ParseOnly.parse(argv + ["0"])
      end
    end

    it "cascades the parent's version into a subcommand's man page" do
      result = run(BuiltinsSpec::VersionCascadeApp, ["kid", "--generate-man"])
      result.success?.should be_true
      result.stdout.should contain "9.9.9"
    end

    it "cascades the parent's version into a subcommand's docs" do
      result = run(BuiltinsSpec::VersionCascadeApp, ["kid", "--generate-docs"])
      result.success?.should be_true
      result.stdout.should contain "9.9.9"
    end

    it "rejects a positional alongside a generator builtin and echoes the offending token" do
      result = run(BuiltinsSpec::GeneratorsOn, ["--generate-man", "extra"])
      result.exit_code.should eq 2
      result.stderr.should contain "unexpected positional"
      result.stderr.should contain "extra"
    end
  end

  describe "rename" do
    it "honors a custom --help flag name" do
      result = run(BuiltinsSpec::Renamed, ["--gimme-help"])
      result.success?.should be_true
      result.stdout.should contain "Renamed command"
    end

    it "honors a custom short for --help" do
      result = run(BuiltinsSpec::Renamed, ["-?"])
      result.success?.should be_true
      result.stdout.should contain "Renamed command"
    end

    it "no longer responds to the default --help when renamed" do
      result = run(BuiltinsSpec::Renamed, ["--help"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown"
    end

    it "honors a custom --generate-completion name" do
      result = run(BuiltinsSpec::Renamed, ["--complete-this", "bash"])
      result.success?.should be_true
      result.stdout.should contain "complete -F"
    end
  end

  describe "disable flag form, enable subcommand form" do
    it "rejects --help when disabled" do
      result = run(BuiltinsSpec::FlagDisabled, ["--help"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown"
    end

    it "accepts `help` as a subcommand verb" do
      result = run(BuiltinsSpec::FlagDisabled, ["help"])
      result.success?.should be_true
      result.stdout.should contain "Flag-disabled command"
    end

    it "accepts `version` as a subcommand verb" do
      result = run(BuiltinsSpec::FlagDisabled, ["version"])
      result.success?.should be_true
      result.stdout.chomp.should eq "1.0.0"
    end

    it "accepts `completion bash` as a subcommand+arg" do
      result = run(BuiltinsSpec::FlagDisabled, ["completion", "bash"])
      result.success?.should be_true
      result.stdout.should contain "complete -F"
    end
  end

  describe "Levenshtein suggestions cover auto-declared builtin long flags" do
    it "suggests `--help` for `--hlep`" do
      result = run(BuiltinsSpec::Defaults, ["--hlep"])
      result.exit_code.should eq 2
      result.stderr.should contain "--hlep"
      result.stderr.should contain %(did you mean "--help")
    end

    it "suggests the configured custom name when renamed" do
      result = run(BuiltinsSpec::Renamed, ["--gimme-hlep"])
      result.exit_code.should eq 2
      result.stderr.should contain %(did you mean "--gimme-help")
    end
  end

  describe "Levenshtein suggestions cover builtin subcommands" do
    it "suggests `help` for a typo when builtin help subcommand is configured" do
      result = run(BuiltinsSpec::FlagDisabled, ["halp"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      result.stderr.should contain %(did you mean "help")
    end
  end

  describe "completion surfaces configured builtins via __complete" do
    it "lists configured builtin long flags when cursor is `--`" do
      result = run(BuiltinsSpec::Renamed, ["__faceplate_complete", "--", "--"])
      result.success?.should be_true
      result.stdout.should contain "--gimme-help"
      result.stdout.should contain "--complete-this"
    end

    it "lists configured builtin subcommands when cursor is empty at root" do
      result = run(BuiltinsSpec::FlagDisabled, ["__faceplate_complete", "--", ""])
      result.success?.should be_true
      result.stdout.should contain "help"
      result.stdout.should contain "version"
    end
  end

  describe "hybrid (both flag and subcommand enabled)" do
    it "honors --help" do
      result = run(BuiltinsSpec::Hybrid, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Hybrid command"
    end

    it "honors `help` as a subcommand verb" do
      result = run(BuiltinsSpec::Hybrid, ["help"])
      result.success?.should be_true
      result.stdout.should contain "Hybrid command"
    end

    it "`help <subcommand>` renders that subcommand's help" do
      result = run(BuiltinsSpec::Hybrid, ["help", "hybrid-child"])
      result.success?.should be_true
      result.stdout.should contain "hybrid-child"
    end
  end

  describe "subcommand-only builtin inheritance" do
    it "keeps the inherited help subcommand without re-emitting the flag" do
      schema = BuiltinsSpec::SubcommandOnlyChild.schema
      schema.actions.map(&.flag).should_not contain "help"
      schema.subcommands.map(&.canonical).should contain "help"
    end

    it "lets a child add the help flag over a subcommand-only concrete base" do
      result = run(BuiltinsSpec::SubOnlyFlagChild, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Usage"
    end

    it "lets a child add the help subcommand over an auto-emitted-flag base" do
      BuiltinsSpec::AddSubOverAutoFlag.schema.subcommands.map(&.canonical).should contain "help"
      run(BuiltinsSpec::AddSubOverAutoFlag, ["--help"]).success?.should be_true
      run(BuiltinsSpec::AddSubOverAutoFlag, ["help"]).success?.should be_true
    end

    it "lets a child add the help subcommand over an explicitly-configured-flag base" do
      BuiltinsSpec::AddSubOverExplicitFlag.schema.subcommands.map(&.canonical).should contain "help"
      run(BuiltinsSpec::AddSubOverExplicitFlag, ["--help"]).success?.should be_true
      run(BuiltinsSpec::AddSubOverExplicitFlag, ["help"]).success?.should be_true
    end
  end

  describe "user fields that claim builtin names" do
    it "treats a disabled builtin's field name as the user's field" do
      result = run(BuiltinsSpec::ReclaimedHelp, ["--help=custom"])
      result.success?.should be_true
      result.stdout.should contain "user-help=custom"
      result.stdout.should_not contain "Usage:"
    end

    it "allows `option help` takeover alongside an independent `help` subcommand" do
      taken = run(BuiltinsSpec::HelpTakeoverWithSub, ["--help"])
      taken.success?.should be_true
      taken.stdout.should contain "user-help=true"
      taken.stdout.should_not contain "Usage:"

      sub = run(BuiltinsSpec::HelpTakeoverWithSub, ["help"])
      sub.success?.should be_true
      sub.stdout.should contain "Usage:"
    end

    it "keeps an inherited user help option instead of emitting a help action" do
      result = run(BuiltinsSpec::InheritedUserHelpLeaf, ["--help", "ignored"])
      result.exit_code.should eq 0
      result.stdout.should contain "help=\"ignored\""
    end

    it "keeps the builtin help action when the user remaps the help ivar long" do
      result = run(BuiltinsSpec::RemappedHelpOption, ["--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage:"
    end

    it "populates the user's remapped help ivar" do
      result = run(BuiltinsSpec::RemappedHelpOption, ["--topic", "intro"])
      result.exit_code.should eq 0
      result.stdout.should contain "topic=\"intro\""
    end

    it "does not tag a user help field as a builtin while preserving the help subcommand" do
      field = BuiltinsSpec::ReclaimedHelpField.schema.find_by_long("help")
      field.should_not be_nil
      field.not_nil!.builtin_kind.should be_nil
      BuiltinsSpec::ReclaimedHelpField.schema.subcommands.map(&.canonical).should contain "help"
    end

    it "lets `action :help` take over the builtin help flag" do
      result = run(BuiltinsSpec::UserHelpAction, ["--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "user-help-action"
      result.stdout.should_not contain "Usage:"
    end

    it "emits exactly one help action when the user declares `action :help`" do
      helps = BuiltinsSpec::UserHelpAction.schema.actions.select { |a| a.flag == "help" }
      helps.size.should eq 1
      helps.first.builtin?.should be_false
    end

    it "lets `action :version` take over the builtin version flag" do
      result = run(BuiltinsSpec::UserVersionAction, ["--version"])
      result.exit_code.should eq 0
      result.stdout.should contain "user-version-action"
    end

    it "keeps the builtin help subcommand while `action :help` owns the flag" do
      flag_result = run(BuiltinsSpec::UserHelpActionWithSubcommand, ["--help"])
      flag_result.exit_code.should eq 0
      flag_result.stdout.should contain "user-help-action"

      sub_result = run(BuiltinsSpec::UserHelpActionWithSubcommand, ["help"])
      sub_result.success?.should be_true
      sub_result.stdout.should contain "help-action-with-sub"
    end
  end

  describe "incremental builtin configuration" do
    it "does not resurrect a disabled help flag when enabling the subcommand later" do
      schema = BuiltinsSpec::ChainedHelpBuiltins.schema
      schema.actions.map(&.flag).should_not contain "help"
      schema.subcommands.map(&.canonical).should contain "help"
    end

    it "restores default but not explicitly disabled aliases when re-enabling flags" do
      actions = BuiltinsSpec::ReenabledFlags.schema.actions
      actions.map { |a| {a.flag, a.short} }.should eq [{"usage", "h"}, {"release", nil}]
    end

    it "merges descendant overrides with inherited settings" do
      schema = BuiltinsSpec::PartialBuiltinChild.schema
      schema.actions.map(&.flag).should_not contain "help"
      schema.subcommands.map(&.canonical).should contain "help"
    end
  end

  describe "builtin action priority" do
    it "renders help before generator argument validation" do
      result = run(BuiltinsSpec::GeneratorHelpPriority, ["--help", "--generate-man", "extra"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
    end
  end
end

describe "action macro" do
  describe "basic firing" do
    it "fires on the long form" do
      ActionSpec::Dump.dumped = false
      result = run(ActionSpec::Dump, ["--dump"])
      result.exit_code.should eq 0
      ActionSpec::Dump.dumped?.should be_true
    end

    it "fires on the short form" do
      ActionSpec::Dump.dumped = false
      result = run(ActionSpec::Dump, ["-d"])
      result.exit_code.should eq 0
      ActionSpec::Dump.dumped?.should be_true
    end

    it "does not fire when absent" do
      ActionSpec::Dump.dumped = false
      result = run(ActionSpec::Dump, [] of String)
      result.exit_code.should eq 0
      result.stdout.should contain "normal run"
      ActionSpec::Dump.dumped?.should be_false
    end
  end

  describe "schema surface" do
    it "exposes actions through Schema#actions" do
      action = ActionSpec::Dump.schema.actions.find { |a| a.name == "dump" }
      action.should_not be_nil
      action.not_nil!.flag.should eq "dump"
      action.not_nil!.short.should eq "d"
      action.not_nil!.description.should eq "Dump and exit"
      action.not_nil!.builtin?.should be_false
    end

    it "does not allocate an ivar-backed field" do
      ActionSpec::Dump.schema.fields.map(&.name).should_not contain "dump"
    end

    it "renders in the help options block" do
      result = run(ActionSpec::Dump, ["--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "--dump"
      result.stdout.should contain "Dump and exit"
    end
  end

  describe "value rejection" do
    it "rejects long action values" do
      ActionSpec::Dump.dumped = false
      result = run(ActionSpec::Dump, ["--dump=foo"])
      result.exit_code.should eq 2
      result.stderr.should contain "takes no value"
    end

    it "rejects short action attached values" do
      ActionSpec::Dump.dumped = false
      result = run(ActionSpec::Dump, ["-d=xyz"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "takes no value"
      ActionSpec::Dump.dumped?.should be_false
    end
  end

  describe "builtins as actions" do
    it "stores help in schema.actions, not schema.options" do
      ActionSpec::BuiltinHost.schema.actions.any? { |a| a.name == "help" }.should be_true
      ActionSpec::BuiltinHost.schema.options.any? { |option| option.long == "help" }.should be_false
    end

    it "stores version in schema.actions, not schema.options" do
      ActionSpec::BuiltinHost.schema.actions.any? { |a| a.name == "version" }.should be_true
      ActionSpec::BuiltinHost.schema.options.any? { |option| option.long == "version" }.should be_false
    end

    it "still renders help" do
      result = run(ActionSpec::BuiltinHost, ["--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
    end

    it "still prints version output successfully" do
      result = run(ActionSpec::BuiltinHost, ["--version"])
      result.exit_code.should eq 0
    end
  end

  describe "dispatch errors" do
    it "lets help win over root dispatch errors" do
      result = run(ActionSpec::DispatchRoot, ["--help", "bogus"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
    end

    it "lets help win over child dispatch errors" do
      result = run(ActionSpec::DispatchRoot, ["child", "--help", "bogus2"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
    end

    it "lets version win over dispatch errors" do
      result = run(ActionSpec::DispatchRoot, ["--version", "bogus"])
      result.success?.should be_true
      result.stdout.chomp.should eq "1.2.3"
    end

    it "does not run a user action that would exit before the dispatch error" do
      ActionSpec::DispatchRoot.fired = false
      result = run(ActionSpec::DispatchRoot, ["--dump", "bogus"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      result.stdout.should be_empty
      ActionSpec::DispatchRoot.fired?.should be_false
    end

    it "does not run non-raising actions or process env on dispatch failure" do
      ActionSpec::DispatchRoot.fired = false
      result = run(ActionSpec::DispatchRoot, ["--log", "bogus"], env: {"ACTION_PORT" => "not-an-int"})
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      result.stderr.should_not contain "ACTION_PORT"
      ActionSpec::DispatchRoot.fired?.should be_false
    end

    it "fires non-raising actions and still runs call on normal dispatch" do
      ActionSpec::DispatchRoot.fired = false
      result = run(ActionSpec::DispatchRoot, ["--log"])
      result.success?.should be_true
      result.stdout.should contain "call"
      ActionSpec::DispatchRoot.fired?.should be_true
    end

    it "does not instantiate a command on dispatch failure" do
      ActionSpec::NoActionInitProbe.initialized = false
      result = run(ActionSpec::NoActionInitProbe, ["bogus"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      ActionSpec::NoActionInitProbe.initialized?.should be_false
    end
  end

  describe "argv ordering" do
    it "user action bodies see argv-populated state" do
      ActionSpec::PostArgvAction.dumped_name = nil
      result = run(ActionSpec::PostArgvAction, ["--dump", "--name", "later"])
      result.exit_code.should eq 0
      ActionSpec::PostArgvAction.dumped_name.should eq "later"
    end

    it "parse errors elsewhere cancel the action" do
      ActionSpec::PostArgvAction.dumped_name = nil
      result = run(ActionSpec::PostArgvAction, ["--dump", "--bad-flag"])
      result.exit_code.should_not eq 0
      ActionSpec::PostArgvAction.dumped_name.should be_nil
    end

    it "pre-scan walks past user actions to find builtin help" do
      ActionSpec::PrescanUserAction.help_first = true
      ActionSpec::PrescanUserAction.dump_fired = false
      result = run(ActionSpec::PrescanUserAction, ["--dump", "--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage:"
      ActionSpec::PrescanUserAction.dump_fired?.should be_false
    ensure
      ActionSpec::PrescanUserAction.help_first = false
    end
  end

  describe "short forms" do
    it "fires digit short actions" do
      ActionSpec::DigitShortAction.fired = false
      result = run(ActionSpec::DigitShortAction, ["-1"])
      result.exit_code.should eq 0
      ActionSpec::DigitShortAction.fired?.should be_true
    end

    it "renders short-only actions without a dangling comma" do
      result = run(ActionSpec::ShortOnly, ["--help"])
      line = result.stdout.lines.find(&.includes?("short-only action"))
      line.should_not be_nil
      line.not_nil!.should contain "-p"
      line.not_nil!.should_not match(/-p,\s+(?:short-only action|$)/)
    end
  end
end
