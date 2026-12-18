require "../spec_helper"

module CompletionCallbackSpec
  class App < Faceplate::Command
    option preset : String? do
      description "Preset profile"
      completion do |current|
        %w[fast safe minimal].select(&.starts_with?(current))
      end
    end

    option label : String?

    option boom : String? do
      completion do |_current|
        raise "boom"
      end
    end

    option blankc : String? do
      completion do |_current|
        [""]
      end
    end

    option ctrlc : String? do
      completion do |_current|
        ["safe", "ba#{0x9b.chr}d"]
      end
    end

    def call : Int32?
      0
    end
  end

  class Child < Faceplate::Command
    description "Child"

    option scope : String? do
      completion do |current|
        %w[user system project].select(&.starts_with?(current))
      end
    end

    def call : Int32?
      0
    end
  end

  class Root < Faceplate::Command
    description "Root with child"
    option config : String?, description: "Config path"
    flag verbose, short: "v"
    subcommand Child, as: "child"

    def call : Int32?
      0
    end
  end

  class Depth2Leaf < Faceplate::Command
    argument target : String do
      completion { |current| %w[alpha beta].select(&.starts_with?(current)) }
    end

    def call : Int32?
      0
    end
  end

  class Depth2Mid < Faceplate::Command
    subcommand Depth2Leaf, as: "leaf"

    def call : Int32?
      0
    end
  end

  class Depth2Root < Faceplate::Command
    subcommand Depth2Mid, as: "mid"

    def call : Int32?
      0
    end
  end

  class TwoPositionals < Faceplate::Command
    argument first : String do
      completion { |current| %w[a1 a2].select(&.starts_with?(current)) }
    end
    argument second : String do
      completion { |current| %w[b1 b2].select(&.starts_with?(current)) }
    end

    def call : Int32?
      0
    end
  end

  class PathCompletion < Faceplate::Command
    option config : Path?
    argument dest : Path?
    option preset : Path? do
      completion { |_p| %w[alpha beta] }
    end
    option label : String?
    option outfile : Path?, short: "o"

    def call : Int32?
      0
    end
  end

  enum HashCompMode
    Fast
    Safe
  end

  class HashCompletion < Faceplate::Command
    option modes : Hash(String, HashCompMode) = {} of String => HashCompMode
    option paths : Hash(String, Path) = {} of String => Path

    def call : Int32?
      0
    end
  end
end

module CompletionBehaviorSpec
  class RequiredLong < Faceplate::Command
    option endpoint : String, long: "url"

    def call : Int32?
      stdout.puts endpoint
      0
    end
  end

  enum ShortMode
    Fast
    Safe
  end

  class ShortEq < Faceplate::Command
    option mode : ShortMode = ShortMode::Fast, short: "m"

    def call : Int32?
      0
    end
  end

  class ShortFlagsApp < Faceplate::Command
    option port : Int32 = 8080, short: "p"
    option verbose : Bool = false, short: "v"

    def call : Int32?
      0
    end
  end

  class ParamlessValueCompletion < Faceplate::Command
    option level : Int32 = 0, accumulate: true, short: "l" do
      completion { |_c| %w[1 2 3] }
    end
    option verbose : Bool = false, short: "v" do
      completion { |_c| %w[true false] }
    end

    def call : Int32?
      0
    end
  end

  enum CompMode
    Quick
    Thorough
  end

  class CompletionEnumApp < Faceplate::Command
    option mode : CompMode?, short: "m"
    argument target : CompMode? = nil

    def call : Int32?
      0
    end
  end

  class CompletionEscape < Faceplate::Command
    option foo : String?, description: "first\nsecond"

    def call : Int32?
      0
    end
  end

  class CompletionWalkerApp < Faceplate::Command
    option config : String?
    option mode : String?, short: "m"
    option preset : String?, short: "p"
    argument target : String?

    def call : Int32?
      0
    end
  end

  class HiddenOptionsLeak < Faceplate::Command
    option secret_config : String?, hidden: true

    class Sub < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand Sub

    def call : Int32?
      0
    end
  end

  class UnknownPathSub < Faceplate::Command
    option scope : String? do
      completion { |_p| %w[user system] }
    end

    def call : Int32?
      0
    end
  end

  class UnknownPathRoot < Faceplate::Command
    subcommand UnknownPathSub, as: "child"

    def call : Int32?
      0
    end
  end

  class DescendSub < Faceplate::Command
    option scope : String? do
      completion { |_p| %w[user system] }
    end

    def call : Int32?
      0
    end
  end

  class DescendRoot < Faceplate::Command
    option port : Int32 = 8080
    subcommand DescendSub, as: "server"

    def call : Int32?
      0
    end
  end

  class VerbWinsLeft < Faceplate::Command
    option port : String?

    def call : Int32?
      0
    end
  end

  class VerbWinsRight < Faceplate::Command
    option port : Bool = false
    option scope : String? do
      completion { |_p| %w[user system] }
    end

    def call : Int32?
      0
    end
  end

  class VerbWinsRoot < Faceplate::Command
    subcommand VerbWinsLeft, as: "left"
    subcommand VerbWinsRight, as: "right"
  end

  class HelpFoo < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class HelpBar < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class HelpTargetApp < Faceplate::Command
    builtin_help subcommand: "help"
    subcommand HelpFoo, as: "foo"
    subcommand HelpBar, as: "bar"

    def call : Int32?
      0
    end
  end

  class HelpGrandchild < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class HelpChild < Faceplate::Command
    subcommand HelpGrandchild, as: "grand"
  end

  class HelpFooNamespace < Faceplate::Command
    subcommand HelpChild, as: "foo"
  end

  class HelpPositionApp < Faceplate::Command
    builtin_help subcommand: "help"
    subcommand HelpFooNamespace, as: "foo"

    def call : Int32?
      0
    end
  end

  class DescendantValueChild < Faceplate::Command
    option port : Int32?, short: "p" do
      completion { |_p| ["alpha", "beta"] }
    end

    def call : Int32?
      0
    end
  end

  class DescendantValueRoot < Faceplate::Command
    subcommand DescendantValueChild, as: "child"

    def call : Int32?
      0
    end
  end

  class ActionCompound < Faceplate::Command
    action :dump, short: "-d" do
    end

    option path : String?, short: "p" do
      completion { |_p| ["alpha", "beta"] }
    end

    def call : Int32?
      0
    end
  end

  class QuestionShort < Faceplate::Command
    option quiet : Bool = false, short: "?", description: "Quiet mode"

    def call : Int32?
      0
    end
  end

  enum HiddenMode
    Alpha
    Beta
  end

  class HiddenEnum < Faceplate::Command
    option secret : HiddenMode = HiddenMode::Alpha, hidden: true

    def call : Int32?
      0
    end
  end

  class ControlCandidate < Faceplate::Command
    option mode : String? do
      completion { |_partial| ["safe\e[31mEVIL\e[0m"] }
    end

    def call : Int32?
      0
    end
  end

  class ProtocolCandidate < Faceplate::Command
    option choice : String? do
      completion { |_p| ["normal\ttab-injected", "second\nline", "alpha*", "file[1].cr"] }
    end

    def call : Int32?
      0
    end
  end

  class DescriptionWhitespace < Faceplate::Command
    option choice : String?, description: "first line\nsecond line" do
      completion { |_p| ["one", "two"] }
    end

    def call : Int32?
      0
    end
  end

  class CompletionSubcommandShells < Faceplate::Command
    builtin_completion subcommand: "completion"

    def call : Int32?
      0
    end
  end

  class MagicArgApp < Faceplate::Command
    argument name : String

    def call : Int32?
      stdout.puts "name=#{name}"
      0
    end
  end
end

private def run(klass, argv)
  Faceplate::TestRunner.run(klass, argv)
end

describe "dynamic completion callbacks" do
  describe "schema" do
    it "exposes dynamic_completion? = true for fields with a completion block" do
      field = CompletionCallbackSpec::App.schema.fields.find! { |candidate| candidate.name == "preset" }
      field.dynamic_completion?.should be_true
    end

    it "is false for plain options" do
      field = CompletionCallbackSpec::App.schema.fields.find! { |candidate| candidate.name == "label" }
      field.dynamic_completion?.should be_false
    end
  end

  describe "class-method dispatcher (`__faceplate_complete`)" do
    it "routes by field name to the registered callback" do
      candidates = CompletionCallbackSpec::App.__faceplate_complete("preset", "fa")
      candidates.should eq ["fast"]
    end

    it "returns empty for fields without a callback" do
      candidates = CompletionCallbackSpec::App.__faceplate_complete("label", "x")
      candidates.should be_empty
    end

    it "returns empty for unknown fields" do
      candidates = CompletionCallbackSpec::App.__faceplate_complete("nope", "")
      candidates.should be_empty
    end
  end

  describe "runtime `__faceplate_complete` intercept (unified protocol)" do
    it "completes option value when previous word is a value-taking flag" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--preset", "f"])
      result.success?.should be_true
      result.stdout.lines.should eq ["fast"]
    end

    it "passes the partial word through unchanged (empty cursor)" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--preset", ""])
      result.success?.should be_true
      result.stdout.lines.should eq ["fast", "safe", "minimal"]
    end

    it "resolves subpath via subcommand verbs in the argv" do
      result = run(CompletionCallbackSpec::Root, ["__faceplate_complete", "--", "child", "--scope", "us"])
      result.success?.should be_true
      result.stdout.lines.should eq ["user"]
    end

    it "returns empty (exit 0) when the callback raises" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--boom", "x"])
      result.success?.should be_true
      result.stdout.should be_empty
    end

    it "propagates the callback error when FACEPLATE_COMPLETE_DEBUG is set" do
      expect_raises(Exception, "boom") do
        Faceplate::TestRunner.run(
          CompletionCallbackSpec::App,
          ["__faceplate_complete", "--", "--boom", "x"],
          env: {"FACEPLATE_COMPLETE_DEBUG" => "1"},
        )
      end
    end

    it "emits no blank entry when a completion block returns an empty string" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--blankc", ""])
      result.success?.should be_true
      result.stdout.should be_empty
    end

    it "drops a completion candidate carrying a C1 control byte" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--ctrlc", ""])
      result.success?.should be_true
      result.stdout.should contain "safe"
      result.stdout.should_not contain 0x9b.chr
    end

    it "signals native file completion for a Path option value" do
      result = run(CompletionCallbackSpec::PathCompletion, ["__faceplate_complete", "--", "--config", ""])
      result.exit_code.should eq Faceplate::CompletionEngine::FILE_COMPLETION_STATUS
      result.stdout.should be_empty
    end

    it "signals native file completion for a Path positional argument" do
      result = run(CompletionCallbackSpec::PathCompletion, ["__faceplate_complete", "--", ""])
      result.exit_code.should eq Faceplate::CompletionEngine::FILE_COMPLETION_STATUS
      result.stdout.should be_empty
    end

    it "does NOT signal files for a Path with a completion block (its candidates win)" do
      result = run(CompletionCallbackSpec::PathCompletion, ["__faceplate_complete", "--", "--preset", ""])
      result.success?.should be_true
      result.stdout.lines.should eq ["alpha", "beta"]
    end

    it "does NOT signal files for a non-Path value with no candidates" do
      result = run(CompletionCallbackSpec::PathCompletion, ["__faceplate_complete", "--", "--label", ""])
      result.success?.should be_true
      result.stdout.should be_empty
    end

    it "falls through to option names for a bare Path short (not a dead file handoff)" do
      result = run(CompletionCallbackSpec::PathCompletion, ["__faceplate_complete", "--", "-o"])
      result.exit_code.should_not eq Faceplate::CompletionEngine::FILE_COMPLETION_STATUS
      result.success?.should be_true
      result.stdout.should contain "--outfile"
    end

    it "still signals files for a Path short as a separate token" do
      result = run(CompletionCallbackSpec::PathCompletion, ["__faceplate_complete", "--", "-o", ""])
      result.exit_code.should eq Faceplate::CompletionEngine::FILE_COMPLETION_STATUS
    end

    it "still signals files for a long Path with a `=` wordbreak" do
      result = run(CompletionCallbackSpec::PathCompletion, ["__faceplate_complete", "--", "--outfile="])
      result.exit_code.should eq Faceplate::CompletionEngine::FILE_COMPLETION_STATUS
    end

    it "offers no bare enum choices for a Hash-valued option (`key=value` slot)" do
      result = run(CompletionCallbackSpec::HashCompletion, ["__faceplate_complete", "--", "--modes", ""])
      result.success?.should be_true
      result.stdout.should be_empty
    end

    it "does NOT hand a Hash(String, Path) slot off to filename completion" do
      result = run(CompletionCallbackSpec::HashCompletion, ["__faceplate_complete", "--", "--paths", ""])
      result.exit_code.should_not eq Faceplate::CompletionEngine::FILE_COMPLETION_STATUS
      result.success?.should be_true
      result.stdout.should be_empty
    end

    it "emits option names when cursor is `--`" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--"])
      result.success?.should be_true
      result.stdout.should contain "--preset"
      result.stdout.should contain "--label"
    end

    it "emits actions (--help) before user options, matching help's ordering" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "-"])
      result.success?.should be_true
      names = result.stdout.lines.map(&.split('\t').first)
      help_idx = names.index!("--help")
      preset_idx = names.index!("--preset")
      help_idx.should be < preset_idx
    end

    it "falls through to normal dispatch when args are missing the `--` separator" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete"])
      result.exit_code.should eq 2
      result.stderr.should contain "unexpected positional argument"
    end

    it "completes the value when current token is `--option=<partial>`" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--preset=f"])
      result.success?.should be_true
      result.stdout.lines.should eq ["--preset=fast"]
    end

    it "`--option=` (empty value) emits all candidates" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--preset="])
      result.success?.should be_true
      result.stdout.lines.should eq ["--preset=fast", "--preset=safe", "--preset=minimal"]
    end

    it "walks past flag+value pairs to find the subcommand" do
      result = run(CompletionCallbackSpec::Root,
        ["__faceplate_complete", "--", "--config", "/tmp/c", "child", "--scope", "us"])
      result.success?.should be_true
      result.stdout.lines.should eq ["user"]
    end

    it "walks past parameterless flags to find the subcommand" do
      result = run(CompletionCallbackSpec::Root,
        ["__faceplate_complete", "--", "-v", "child", "--scope", "us"])
      result.success?.should be_true
      result.stdout.lines.should eq ["user"]
    end

    it "resolves the next positional after a leading `--`" do
      result = run(CompletionCallbackSpec::TwoPositionals,
        ["__faceplate_complete", "--", "--", "one", ""])
      result.success?.should be_true
      result.stdout.should contain "b1"
      result.stdout.should_not contain "a1"
    end

    it "completes a positional two subcommand levels deep" do
      result = run(CompletionCallbackSpec::Depth2Root,
        ["__faceplate_complete", "--", "mid", "leaf", ""])
      result.success?.should be_true
      result.stdout.should contain "alpha"
      result.stdout.should contain "beta"
    end

    it "completing past `--` returns only positional candidates (no option names)" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--", "-"])
      result.success?.should be_true
      result.stdout.should_not contain "--preset"
      result.stdout.should_not contain "--label"
    end

    it "completing the value of a flag whose value starts with `-` (e.g. `--preset -<TAB>`)" do
      result = run(CompletionCallbackSpec::App, ["__faceplate_complete", "--", "--preset", "-"])
      result.success?.should be_true
      result.stdout.should_not contain "--label"
      result.stdout.should_not contain "--preset"
    end
  end
end

describe "completion protocol edge cases" do
  describe "magic token" do
    it "treats the old bare token as normal argv" do
      result = run(CompletionBehaviorSpec::RequiredLong, ["__complete"])
      result.exit_code.should eq 2
      result.stderr.should_not contain "completion"
    end

    it "intercepts the supported token with separator" do
      result = run(CompletionBehaviorSpec::RequiredLong, ["__faceplate_complete", "--", "--"])
      result.success?.should be_true
      result.stdout.should contain "--url"
    end

    it "passes a bare supported token through to a positional argument" do
      result = run(CompletionBehaviorSpec::MagicArgApp, ["__faceplate_complete"])
      result.exit_code.should eq 0
      result.stdout.should contain "name=__faceplate_complete"
    end

    it "still intercepts the supported token when followed by separator" do
      result = run(CompletionBehaviorSpec::MagicArgApp, ["__faceplate_complete", "--", ""])
      result.exit_code.should eq 0
    end
  end

  describe "short and enum value shapes" do
    it "completes short equals forms with enum values" do
      result = run(CompletionBehaviorSpec::ShortEq, ["__faceplate_complete", "--", "-m=f"])
      result.success?.should be_true
      result.stdout.should contain "-m=fast"
      result.stdout.should_not contain "--help"
    end

    it "emits short option names when current is a dash" do
      result = run(CompletionBehaviorSpec::ShortFlagsApp, ["__faceplate_complete", "--", "-"])
      result.exit_code.should eq 0
      result.stdout.should contain "-p"
      result.stdout.should contain "-v"
      result.stdout.should contain "--port"
    end

    it "falls through to option names for a bare value-taking short with no candidates" do
      result = run(CompletionBehaviorSpec::ShortFlagsApp, ["__faceplate_complete", "--", "-p"])
      result.exit_code.should eq 0
      result.stdout.should contain "--port"
    end

    it "completes short equals enum values with prefixes" do
      result = run(CompletionBehaviorSpec::CompletionEnumApp, ["__faceplate_complete", "--", "-m=qu"])
      result.exit_code.should eq 0
      result.stdout.should contain "-m=quick"
    end

    it "offers no `=` values for a count flag (it takes none in any form)" do
      run(CompletionBehaviorSpec::ParamlessValueCompletion, ["__faceplate_complete", "--", "--level="]).stdout.strip.should be_empty
      run(CompletionBehaviorSpec::ParamlessValueCompletion, ["__faceplate_complete", "--", "-l="]).stdout.strip.should be_empty
    end

    it "offers no `=` values for a SHORT Bool switch (the matcher rejects `-v=`)" do
      run(CompletionBehaviorSpec::ParamlessValueCompletion, ["__faceplate_complete", "--", "-v="]).stdout.strip.should be_empty
    end

    it "still offers `=` values for a LONG Bool switch (the matcher accepts `--verbose=`)" do
      result = run(CompletionBehaviorSpec::ParamlessValueCompletion, ["__faceplate_complete", "--", "--verbose="])
      result.stdout.should contain "--verbose=true"
      result.stdout.should contain "--verbose=false"
    end

    it "completes attached short enum values" do
      result = run(CompletionBehaviorSpec::CompletionEnumApp, ["__faceplate_complete", "--", "-mqu"])
      result.exit_code.should eq 0
      result.stdout.should contain "-mquick"
      result.stdout.should_not contain "--mode"
    end

    it "completes positional enum arguments" do
      result = run(CompletionBehaviorSpec::CompletionEnumApp, ["__faceplate_complete", "--", ""])
      result.exit_code.should eq 0
      result.stdout.should contain "quick"
      result.stdout.should contain "thorough"
    end

    it "preserves valid question-mark short names" do
      result = run(CompletionBehaviorSpec::QuestionShort, ["__faceplate_complete", "--", "-"])
      result.exit_code.should eq 0
      result.stdout.should contain "-?"
      result.stdout.should_not contain "-_\t"
    end
  end

  describe "walker parity" do
    it "treats an option-looking token after a value-taker as its value" do
      result = run(CompletionBehaviorSpec::CompletionWalkerApp,
        ["__faceplate_complete", "--", "--config", "--mode", ""])
      result.exit_code.should eq 0
    end

    it "tracks the terminator across positionals" do
      result = run(CompletionBehaviorSpec::CompletionWalkerApp,
        ["__faceplate_complete", "--", "foo", "--", "-"])
      result.exit_code.should eq 0
      result.stdout.should_not contain "--config"
      result.stdout.should_not contain "--mode"
    end

    it "stops walking past an unknown non-option token" do
      result = run(CompletionBehaviorSpec::UnknownPathRoot,
        ["__faceplate_complete", "--", "bogus", "child", "--scope", ""])
      result.exit_code.should eq 0
      result.stdout.should_not contain "user"
      result.stdout.should_not contain "system"
    end

    it "descends through root option values to the subcommand" do
      result = run(CompletionBehaviorSpec::DescendRoot,
        ["__faceplate_complete", "--", "--port", "9000", "server", "--"])
      result.exit_code.should eq 0
      result.stdout.should contain "--scope"
    end

    it "dispatches the verb past an out-of-scope pre-verb flag" do
      result = run(CompletionBehaviorSpec::VerbWinsRoot,
        ["__faceplate_complete", "--", "--port", "right", "--scope", ""])
      result.exit_code.should eq 0
      result.stdout.should contain "user"
      result.stdout.should contain "system"
    end

    it "walks past user actions inside compound shorts" do
      result = run(CompletionBehaviorSpec::ActionCompound, ["__faceplate_complete", "--", "-dp"])
      result.exit_code.should eq 0
      result.stdout.should contain "-dpalpha"
      result.stdout.should contain "-dpbeta"
    end
  end

  describe "subcommand-owned value-takers" do
    it "does not complete a subcommand-only flag's values before its verb" do
      result = run(CompletionBehaviorSpec::DescendantValueRoot,
        ["__faceplate_complete", "--", "--port", ""])
      result.exit_code.should eq 0
      result.stdout.should contain "child"
      result.stdout.should_not contain "alpha"
      result.stdout.should_not contain "beta"
    end

    it "completes a value-taker's values after its subcommand verb" do
      result = run(CompletionBehaviorSpec::DescendantValueRoot,
        ["__faceplate_complete", "--", "child", "--port", ""])
      result.exit_code.should eq 0
      result.stdout.should contain "alpha"
      result.stdout.should contain "beta"
    end

    it "does not complete an attached long value before the verb" do
      result = run(CompletionBehaviorSpec::DescendantValueRoot,
        ["__faceplate_complete", "--", "--port="])
      result.exit_code.should eq 0
      result.stdout.should_not contain "alpha"
      result.stdout.should_not contain "beta"
    end

    it "completes attached long values after the verb" do
      result = run(CompletionBehaviorSpec::DescendantValueRoot,
        ["__faceplate_complete", "--", "child", "--port="])
      result.exit_code.should eq 0
      result.stdout.should contain "alpha"
      result.stdout.should contain "beta"
    end

    it "does not complete an attached short value before the verb" do
      result = run(CompletionBehaviorSpec::DescendantValueRoot,
        ["__faceplate_complete", "--", "-pa"])
      result.exit_code.should eq 0
      result.stdout.should_not contain "alpha"
    end

    it "completes attached short values after the verb" do
      result = run(CompletionBehaviorSpec::DescendantValueRoot,
        ["__faceplate_complete", "--", "child", "-pa"])
      result.exit_code.should eq 0
      result.stdout.should contain "alpha"
    end
  end

  describe "hidden fields" do
    it "hides hidden options from completion output" do
      result = run(CompletionBehaviorSpec::HiddenOptionsLeak, ["__faceplate_complete", "--", "--"])
      result.stdout.should_not contain "--secret-config"
    end

    it "does not emit hidden enum choices" do
      result = run(CompletionBehaviorSpec::HiddenEnum, ["__faceplate_complete", "--", "--secret="])
      result.exit_code.should eq 0
      result.stdout.should_not contain "alpha"
      result.stdout.should_not contain "beta"
    end
  end

  describe "sanitization" do
    it "replaces newlines in descriptions" do
      result = run(CompletionBehaviorSpec::CompletionEscape, ["__faceplate_complete", "--", "--"])
      result.exit_code.should eq 0
      lines = result.stdout.lines.reject(&.empty?)
      lines.should_not contain "second"
    end

    it "strips escape and bell bytes from dynamic candidates" do
      result = run(CompletionBehaviorSpec::ControlCandidate, ["__faceplate_complete", "--", "--mode", ""])
      result.exit_code.should eq 0
      result.stdout.should_not contain "\e"
      result.stdout.should_not contain "\x07"
    end

    it "drops candidate values carrying protocol-breaking control bytes" do
      result = run(CompletionBehaviorSpec::ProtocolCandidate, ["__faceplate_complete", "--", "--choice", ""])
      result.exit_code.should eq 0
      result.stdout.should_not contain "tab-injected"
      result.stdout.should_not contain "normal_tab-injected"
      result.stdout.should_not contain "second"
    end

    it "preserves shell-safe metacharacters in candidate values" do
      result = run(CompletionBehaviorSpec::ProtocolCandidate, ["__faceplate_complete", "--", "--choice", ""])
      result.exit_code.should eq 0
      result.stdout.should contain "alpha*"
      result.stdout.should contain "file[1].cr"
    end

    it "flattens multi-line descriptions with spaces" do
      result = run(CompletionBehaviorSpec::DescriptionWhitespace, ["__faceplate_complete", "--", "--"])
      result.exit_code.should eq 0
      result.stdout.should contain "first line second line"
      result.stdout.should_not contain "first line_second line"
    end
  end

  describe "builtin completion subcommands" do
    it "suggests supported shells" do
      result = run(CompletionBehaviorSpec::CompletionSubcommandShells,
        ["__faceplate_complete", "--", "completion", ""])
      result.exit_code.should eq 0
      result.stdout.should contain "bash"
      result.stdout.should contain "zsh"
      result.stdout.should contain "fish"
    end
  end

  describe "help target completion" do
    it "suggests root subcommands after help" do
      result = run(CompletionBehaviorSpec::HelpTargetApp, ["__faceplate_complete", "--", "help", ""])
      result.exit_code.should eq 0
      result.stdout.should contain "foo"
      result.stdout.should contain "bar"
    end

    it "descends by path position when names repeat" do
      result = run(CompletionBehaviorSpec::HelpPositionApp,
        ["__faceplate_complete", "--", "help", "foo", "foo"])
      result.exit_code.should eq 0
      lines = result.stdout.lines.map(&.split('\t').first)
      lines.should contain "foo"
    end
  end
end
