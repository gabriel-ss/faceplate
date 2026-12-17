require "../../spec_helper"

private class ParserProbe < Faceplate::Command
  disable_builtins

  option port : Int32 = 8080, short: "pP", env: "PROBE_PORT"
  option host : String = "0.0.0.0", short: "h", env: "PROBE_HOST"
  option label : String?, long: "tag"

  argument input : Path
  argument output : Path = Path.new("/tmp/out")

  flag dry_run, short: "n"
  flag verbose, short: "v"

  def call : Int32?
    0
  end
end

module ParserMatcherBehaviorSpec
  class ValueTaker < Faceplate::Command
    option text : String?

    def call : Int32?
      stdout.puts "text=#{text.inspect}"
      0
    end
  end

  class RedactProbe < Faceplate::Command
    option force : Bool = false, short: "s"
    option verbose : Int32 = 0, short: "v", accumulate: true
    action :dump, flag: "--dump", short: "d" do
    end

    def call : Int32?
      0
    end
  end

  class CompoundShort < Faceplate::Command
    option port : Int32 = 0, env: "MATCHER_COMPOUND_PORT"
    flag verbose, short: "v"

    def call : Int32?
      0
    end
  end

  class Aliased < Faceplate::Command
    option count : Int32 = 0, short: "n", aliases: %w[num number]

    def call : Int32?
      0
    end
  end

  class AliasedHelp < Faceplate::Command
    option count : Int32 = 0, aliases: %w[num number]
    option flag_with_neg : Bool = false, long: "color", aliases: %w[colour], negation: "no-color"

    def call : Int32?
      0
    end
  end

  class EnvBound < Faceplate::Command
    option port : Int32, env: "PARSER_SERVICE_PORT", long: "service-port"

    def call : Int32?
      0
    end
  end

  enum Mode
    Fast
    Safe
  end

  class EnumAlias < Faceplate::Command
    option mode : Mode = Mode::Fast, short: "m", aliases: %w[mode-name]

    def call : Int32?
      0
    end
  end

  class EnvVsArgv < Faceplate::Command
    option port : Int32 = 0, env: "MATCHER_PORT"

    def call : Int32?
      stdout.puts "port=#{port}"
      0
    end
  end

  class HashEnumOpt < Faceplate::Command
    option mapping : Hash(String, Mode) = {} of String => Mode

    def call : Int32?
      0
    end
  end

  class Negative < Faceplate::Command
    argument n : Int32

    def call : Int32?
      stdout.puts "n=#{n}"
      0
    end
  end

  class CompoundPrescan < Faceplate::Command
    option header : String?, short: "H"

    def call : Int32?
      stdout.puts "ran call"
      0
    end
  end

  class UnknownLongApp < Faceplate::Command
    name "myapp"
    description "test app"
    option output : String?, short: "o"

    def call : Int32?
      stdout.puts "ran"
      0
    end
  end

  class MalformedPrescan < Faceplate::Command
    builtin_man
    option verbose : Int32 = 0, short: "v", accumulate: true
    option mode : String?
    option no_color : Bool = false, negation: "color"

    def call : Int32?
      0
    end
  end

  class HybridChild < Faceplate::Command
    def call : Int32?
      stdout.puts "child"
      0
    end
  end

  class HybridTarget < Faceplate::Command
    option target : String?
    subcommand HybridChild, as: "child"

    def call : Int32?
      stdout.puts "root target=#{target.inspect}"
      0
    end
  end

  class UnknownOptionChild < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class UnknownOptionRoot < Faceplate::Command
    subcommand UnknownOptionChild, as: "child"
  end

  class HiddenSuggestionLeaf < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class HiddenSuggestionRouter < Faceplate::Command
    option secret_config : String?, hidden: true
    subcommand HiddenSuggestionLeaf, as: "leaf"

    def call : Int32?
      0
    end
  end

  class ValueContextSub < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class ValueContextRoot < Faceplate::Command
    option name : String?
    subcommand ValueContextSub, as: "sub"

    def call : Int32?
      0
    end
  end

  class CompoundUnknownScan < Faceplate::Command
    disable_builtins
    option verbose : Bool = false, short: "v"

    class Sub < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand Sub, as: "sub"

    def call : Int32?
      0
    end
  end

  class VerbCollisionSub < Faceplate::Command
    option port : Int32?, short: "p"
    flag other, long: "other", short: "o"

    def call : Int32?
      stdout.puts "port=#{port.inspect} other=#{other?}"
      0
    end
  end

  class VerbCollisionRoot < Faceplate::Command
    option port : Int32?, short: "p"
    flag other, long: "other", short: "o"
    subcommand VerbCollisionSub, as: "mid"

    def call : Int32?
      0
    end
  end

  class UnsharedCountLeaf < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class UnsharedCountRoot < Faceplate::Command
    option verbose : Int32 = 0, short: "v", accumulate: true
    subcommand UnsharedCountLeaf, as: "child"

    def call : Int32?
      0
    end
  end

  class SwitchVLeaf < Faceplate::Command
    flag verbose, short: "v"

    def call : Int32?
      0
    end
  end

  class CountVRoot < Faceplate::Command
    option verbose : Int32 = 0, short: "v", accumulate: true
    subcommand SwitchVLeaf, as: "child"

    def call : Int32?
      0
    end
  end

  class SwitchEq < Faceplate::Command
    flag verbose, short: "v"

    def call : Int32?
      0
    end
  end

  class ActionSuggestionSub < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class ActionSuggestionRoot < Faceplate::Command
    subcommand ActionSuggestionSub, as: "sub"

    def call : Int32?
      0
    end
  end

  class UnifiedSuggestionApp < Faceplate::Command
    option mode : String?, aliases: %w[m]

    action :dump_config, flag: "--dump-config" do
      raise ::Faceplate::Exit.new(0)
    end

    def call : Int32?
      0
    end
  end

  class DigitChild < Faceplate::Command
    argument x : String?

    def call : Int32?
      stdout.puts "x=#{x.inspect}"
      0
    end
  end

  class DigitRoot < Faceplate::Command
    option one : Bool = false, short: "1"
    subcommand DigitChild, as: "child"

    def call : Int32?
      0
    end
  end

  class DirectSourcesApp < Faceplate::Command
    option port : Int32 = 0, env: "DIRECT_SOURCES_PORT"

    def call : Int32?
      0
    end
  end

  class FallbackRoot < Faceplate::Command
    option text : String?
    option verbose : Bool = false, short: "v"
    subcommand ValueContextSub, as: "child"

    def call : Int32?
      0
    end
  end

  class ShapeValueTaker < Faceplate::Command
    option fast : String?, short: "f"

    def call : Int32?
      stdout.puts "fast=#{fast.inspect}"
      0
    end
  end

  class ShapeSwitch < Faceplate::Command
    flag fast, short: "f"

    def call : Int32?
      stdout.puts "fast=#{fast?}"
      0
    end
  end

  class ShapeSwitchWithPositional < Faceplate::Command
    flag fast
    argument name : String

    def call : Int32?
      stdout.puts "fast=#{fast?} name=#{name.inspect}"
      0
    end
  end

  class ShapeRoot < Faceplate::Command
    subcommand ShapeValueTaker, as: "vt"
    subcommand ShapeSwitch, as: "sw"
    subcommand ShapeSwitchWithPositional, as: "pos"
  end

  class InlineOrphanChild < Faceplate::Command
    flag cc, short: "c"
    flag dd, short: "d"

    def call : Int32?
      0
    end
  end

  class InlineOrphanRoot < Faceplate::Command
    flag cc, short: "c"
    option dd : String?, short: "d"
    subcommand InlineOrphanChild, as: "child"

    def call : Int32?
      0
    end
  end

  class SilentShapeChild < Faceplate::Command
    option alpha : String?, short: "a"
    option level : Bool = false
    option tick : Bool = false, short: "k"
    option zap : Bool = false, short: "z"
    option form : String?, short: "f"

    def call : Int32?
      0
    end
  end

  class SilentShapeRoot < Faceplate::Command
    flag alpha, short: "a"
    flag beta, short: "b"
    option level : String?
    option tick : String?, short: "k"
    subcommand SilentShapeChild, as: "child"

    def call : Int32?
      0
    end
  end

  class ScopeErrorChild < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class ScopeErrorRoot < Faceplate::Command
    option dest : String = "", short: "d"
    flag xtra, short: "x"
    subcommand ScopeErrorChild, as: "child"

    def call : Int32?
      0
    end
  end

  class SharedFlagLeaf < Faceplate::Command
    flag fast, short: "f"

    def call : Int32?
      0
    end
  end

  class SharedFlagMid < Faceplate::Command
    subcommand SharedFlagLeaf, as: "leaf"

    def call : Int32?
      0
    end
  end

  class SharedFlagRoot < Faceplate::Command
    flag fast, short: "f"
    subcommand SharedFlagMid, as: "mid"

    def call : Int32?
      0
    end
  end

  class ShapeNegLeaf < Faceplate::Command
    option verbose : Bool = true, negation: "level"

    def call : Int32?
      0
    end
  end

  class ShapeNegRoot < Faceplate::Command
    option level : String?
    subcommand ShapeNegLeaf, as: "child"

    def call : Int32?
      0
    end
  end

  class ShapeActionLeaf < Faceplate::Command
    action :level, flag: "--level" do
      stdout.puts "LEVEL ACTION FIRED"
    end

    def call : Int32?
      0
    end
  end

  class ShapeActionRoot < Faceplate::Command
    option level : String?
    subcommand ShapeActionLeaf, as: "child"

    def call : Int32?
      0
    end
  end

  class ActionShadowOptChild < Faceplate::Command
    option dump : String?

    def call : Int32?
      0
    end
  end

  class ActionShadowSwitchChild < Faceplate::Command
    option dump : Bool = false, short: "d"

    def call : Int32?
      0
    end
  end

  class ActionShadowRoot < Faceplate::Command
    action :dump, flag: "--dump", short: "d" do
      stdout.puts "DUMP FIRED"
    end
    subcommand ActionShadowOptChild, as: "opt"
    subcommand ActionShadowSwitchChild, as: "sw"

    def call : Int32?
      0
    end
  end

  class CompoundShortApp < Faceplate::Command
    option verbose : Int32 = 0, short: "v", accumulate: true, description: "Verbosity"
    flag force, short: "f", description: "Force"

    def call : Int32?
      0
    end
  end

  class DupNameChild < Faceplate::Command
    name "dup"

    def call : Int32?
      0
    end
  end

  class DupNameRoot < Faceplate::Command
    name "dup"
    option rootopt : String = "", short: "R"
    subcommand DupNameChild, as: "child"

    def call : Int32?
      0
    end
  end

  class SymScopeSub < Faceplate::Command
    name "sub"
    option level : String?, short: "f"

    def call : Int32?
      0
    end
  end

  class SymScopeApp < Faceplate::Command
    name "app"
    option dest : String = "", short: "d"
    subcommand SymScopeSub, as: "sub"

    def call : Int32?
      0
    end
  end

  class SymScopeDeploy < Faceplate::Command
    option level : String?

    def call : Int32?
      0
    end
  end

  class AsMismatchApp < Faceplate::Command
    option parentflag : String?
    subcommand SymScopeDeploy, as: "deploy"

    def call : Int32?
      0
    end
  end
end

private def populate(argv : Array(String), env : Hash(String, String) = {} of String => String) : ParserProbe
  ParserProbe.parse(argv, env: env)
end

describe Faceplate::Parser::Matcher do
  describe "long options" do
    it "parses --name=value form" do
      probe = populate(["--port=9000", "in.yml"])
      probe.port.should eq 9000
    end

    it "parses --name value form" do
      probe = populate(["--port", "9000", "in.yml"])
      probe.port.should eq 9000
    end

    it "parses long-aliased options" do
      probe = populate(["--tag", "foo", "in.yml"])
      probe.label.should eq "foo"
    end

    it "raises on missing value for non-flag long option" do
      expect_raises(Faceplate::ParseError, /requires a value/) do
        populate(["--port"])
      end
    end

    it "raises with a Levenshtein suggestion on misspelled long" do
      err = expect_raises(Faceplate::ParseError, /pirt/) do
        populate(["--pirt", "9000", "in.yml"])
      end
      err.suggestion.should eq "port"
    end
  end

  describe "compound short left-to-right firing" do
    it "fires a leading help action before an unknown trailing char (`-hz`)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CompoundShortApp, ["-hz"])
      result.success?.should be_true
      result.stdout.should contain "Usage"
    end

    it "fires a leading help action before the count-attached-value error (`-hv5`)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CompoundShortApp, ["-hv5"])
      result.success?.should be_true
      result.stdout.should contain "Usage"
    end

    it "still errors on an unknown trailing char with no leading action (`-vz`)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CompoundShortApp, ["-vz"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown short"
    end

    it "still errors on a count-attached value with no leading action (`-v5`)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CompoundShortApp, ["-v5"])
      result.exit_code.should eq 2
      result.stderr.should contain "count flag"
    end

    it "does not echo the tail of a malformed short compound" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CompoundShortApp, ["-f-\nOops"])
      result.exit_code.should eq 2
      result.stderr.should contain "unexpected `-`"
      result.stderr.should_not contain "Oops"
    end
  end

  describe "short options" do
    it "parses -s value" do
      probe = populate(["-p", "9000", "in.yml"])
      probe.port.should eq 9000
    end

    it "parses -svalue combined" do
      probe = populate(["-p9000", "in.yml"])
      probe.port.should eq 9000
    end

    it "accepts shorts from the short-string set" do
      probe = populate(["-P", "1234", "in.yml"])
      probe.port.should eq 1234
    end

    it "supports compound boolean shorts" do
      probe = populate(["-nv", "in.yml"])
      probe.dry_run?.should be_true
      probe.verbose?.should be_true
    end

    it "treats remaining chars as value when short consumes one" do
      probe = populate(["-vp9000", "in.yml"])
      probe.verbose?.should be_true
      probe.port.should eq 9000
    end

    it "only strips the first separator on a compound option value" do
      probe = populate(["-vh==foo", "in.yml"])
      probe.verbose?.should be_true
      probe.host.should eq "=foo"
    end

    it "raises on unknown short" do
      expect_raises(Faceplate::ParseError, /-z/) do
        populate(["-z", "in.yml"])
      end
    end

    it "names a stray dash in a short compound, not the -- terminator" do
      err = expect_raises(Faceplate::ParseError) do
        populate(["-v-1", "in.yml"])
      end
      err.message.not_nil!.should contain "unexpected `-` in short compound"
      err.message.not_nil!.should_not contain "unknown short option"
    end
  end

  describe "flags" do
    it "sets to true when present" do
      probe = populate(["--dry-run", "in.yml"])
      probe.dry_run?.should be_true
    end

    it "stays false when absent" do
      probe = populate(["in.yml"])
      probe.dry_run?.should be_false
    end
  end

  describe "positional arguments" do
    it "assigns positionals in declaration order" do
      probe = populate(["src.yml", "dst.yml"])
      probe.input.should eq Path.new("src.yml")
      probe.output.should eq Path.new("dst.yml")
    end

    it "leaves later positionals at their declared default" do
      probe = populate(["src.yml"])
      probe.output.should eq Path.new("/tmp/out")
    end

    it "raises on extra positionals" do
      expect_raises(Faceplate::ParseError, /unexpected positional/) do
        populate(["a", "b", "c"])
      end
    end
  end

  describe "-- terminator" do
    it "treats everything after as positional" do
      probe = populate(["--", "--not-a-flag", "still.yml"])
      probe.input.should eq Path.new("--not-a-flag")
      probe.output.should eq Path.new("still.yml")
    end
  end

  describe "builtin action pre-scan parity" do
    it "does not treat a value-taker's value as a help flag" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ValueTaker, ["--text", "--help"])
      result.success?.should be_true
      result.stdout.should contain "text=\"--help\""
    end

    it "walks compound shorts so help triggers from a non-first char" do
      result = Faceplate::TestRunner.run(
        ParserMatcherBehaviorSpec::CompoundShort,
        ["-vh"],
        env: {"MATCHER_COMPOUND_PORT" => "garbage"},
      )
      result.success?.should be_true
      result.stdout.should contain "--port"
    end

    it "still triggers when help is the first compound short" do
      result = Faceplate::TestRunner.run(
        ParserMatcherBehaviorSpec::CompoundShort,
        ["-hv"],
        env: {"MATCHER_COMPOUND_PORT" => "garbage"},
      )
      result.success?.should be_true
    end

    it "left-to-right compound scanning stops at help before a later value-taker" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CompoundPrescan, ["-hH"])
      result.success?.should be_true
      result.stdout.should contain "Usage:"
    end

    it "left-to-right compound scanning still renders help with a later value present" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CompoundPrescan, ["-hH", "val"])
      result.success?.should be_true
      result.stdout.should contain "Usage:"
    end

    it "lets unknown long options win over later help" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnknownLongApp, ["--unkown", "--help"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "--unkown"
    end

    it "renders help when all earlier tokens are known" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnknownLongApp, ["--output", "x", "--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "test app"
    end

    it "renders plain help" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnknownLongApp, ["--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "test app"
    end
  end

  describe "malformed builtin pre-scan tokens" do
    it "keeps generator values on parsed commands without emitting artifacts" do
      parsed = ParserMatcherBehaviorSpec::MalformedPrescan.parse(["--generate-man"])
      parsed.generate_man.should be_true
    end

    it "rejects malformed generator switches during both parse and run" do
      argv = ["--generate-man=bad"]
      expect_raises(Faceplate::ParseError, /--generate-man/) do
        ParserMatcherBehaviorSpec::MalformedPrescan.parse(argv)
      end
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::MalformedPrescan, argv)
      result.exit_code.should eq 2
      result.stderr.should contain "--generate-man"
    end

    it "errors on unknown short before help" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::MalformedPrescan, ["-z", "--help"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "-z"
    end

    it "errors on attached count values before help" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::MalformedPrescan, ["-v5", "--help"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "count flag"
    end

    it "errors on action values before version" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::MalformedPrescan, ["--help=maybe", "--version"])
      result.exit_code.should_not eq 0
    end

    it "lets a negation inline value pass the pre-scan so help still renders" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::MalformedPrescan, ["--color=true", "--help"])
      result.exit_code.should eq 0
    end
  end

  describe "value slot claimed by verb dispatch" do
    it "does not swallow the following long flag as a missing value" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::VerbCollisionRoot, ["--port", "mid", "--other"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "--port"
      result.stderr.should contain "requires a value"
    end

    it "does not swallow the following short flag as a missing value" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::VerbCollisionRoot, ["-p", "mid", "-o"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "requires a value"
    end
  end

  describe "current-command option scoping" do
    it "rejects a subcommand-only long used before an unknown verb as unknown option" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeRoot, ["--fast", "x", "sw"])
      result.exit_code.should eq 2
      result.stderr.should contain "--fast"
      result.stderr.should contain "unknown option"
      result.stderr.should_not contain "did you mean"
    end

    it "rejects a subcommand-only long even when the following verb resolves" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeRoot, ["--fast", "sw"])
      result.exit_code.should eq 2
      result.stderr.should contain "--fast"
      result.stderr.should contain "unknown option"
      result.stderr.should_not contain "did you mean"
    end

    it "rejects a subcommand-only short even when the following verb resolves" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeRoot, ["-f", "sw"])
      result.exit_code.should eq 2
      result.stderr.should contain "-f"
      result.stderr.should contain "option of"
      result.stderr.should contain "place it after"
    end

    it "rejects a subcommand-only short used before an unknown verb as unknown option" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeRoot, ["-f", "x", "sw"])
      result.exit_code.should eq 2
      result.stderr.should contain "-f"
      result.stderr.should contain "unknown short option"
    end

    it "rejects an ancestor value-taker whose value dropped, flipped as a leaf negation" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeNegRoot, ["--level", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "option of"
    end

    it "rejects an ancestor value-taker whose value dropped, fired as a leaf action" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeActionRoot, ["--level", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "option of"
      result.stdout.should_not contain "LEVEL ACTION FIRED"
    end

    it "tells the user to move a flag shared by root and leaf after the verb" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SharedFlagRoot, ["mid", "--fast", "leaf"])
      result.exit_code.should eq 2
      result.stderr.should contain "place it after"
      result.stderr.should_not contain "can't be combined"
    end

    it "names the owning parent when its own long option precedes a subcommand" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ScopeErrorRoot, ["--dest=x", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "--dest"
      result.stderr.should contain "option of"
      result.stderr.should contain "scoped to the command"
      result.stderr.should_not contain "did you mean"
    end

    it "only suggests options available on the resolved command" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ScopeErrorRoot, ["--dst=x", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown option"
      result.stderr.should_not contain %(did you mean "--dest")
    end

    it "names the owning parent for a bare long option whose value slot the verb claimed" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ScopeErrorRoot, ["--dest", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "--dest"
      result.stderr.should contain "option of"
    end

    it "names the owning parent when its own value-taker short precedes a subcommand" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ScopeErrorRoot, ["-d", "x", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-d"
      result.stderr.should contain "option of"
    end

    it "names the owning parent when its own switch short precedes a subcommand" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ScopeErrorRoot, ["-x", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-x"
      result.stderr.should contain "option of"
    end

    it "still reports a genuinely unknown long as unknown, not a scope error" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ScopeErrorRoot, ["--dset=x", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown option"
      result.stderr.should_not contain "option of"
    end

    it "names the owning parent even when parent and subcommand share a command_name" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::DupNameRoot, ["--rootopt=x", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "--rootopt"
      result.stderr.should contain "option of"
      result.stderr.should contain "Options are scoped to the command they follow"
    end

    it "names the owning parent for a short option under a shared command_name" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::DupNameRoot, ["-R", "x", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-R"
      result.stderr.should contain "option of"
    end

    it "accepts a value-taker flag after its subcommand verb" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeRoot, ["vt", "--fast", "x"])
      result.exit_code.should eq 0
      result.stdout.should contain %(fast="x")
    end

    it "accepts a switch flag after its subcommand verb" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeRoot, ["sw", "--fast"])
      result.exit_code.should eq 0
      result.stdout.should contain "fast=true"
    end

    it "names the flag when a shared flag's value orphans against a mismatched-shape leaf" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::InlineOrphanRoot, ["-cd", "x", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-d"
      result.stderr.should contain "option of"
      result.stderr.should_not contain "unexpected positional"
    end

    it "names the scope mistake on a silent shape mismatch (verb ate the value slot)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SilentShapeRoot, ["--level", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "--level"
      result.stderr.should contain "option of"
    end

    it "names the scope mistake on a silent shape mismatch with an inline value" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SilentShapeRoot, ["--level=true", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "--level"
      result.stderr.should contain "option of"
    end

    it "names the scope mistake on a silent SHORT shape mismatch" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SilentShapeRoot, ["-k", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-k"
      result.stderr.should contain "option of"
    end

    it "blames the ancestor's value-taker, not the compound's last char" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SilentShapeRoot, ["-kz", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-k"
      result.stderr.should contain "option of"
      result.stderr.should_not contain "-z"
    end

    it "does not echo an attached secret when an ancestor value-taker's `-value` shadows a leaf switch" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SilentShapeRoot, ["-k-hunter2", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-k"
      result.stderr.should contain "option of"
      result.stderr.should_not contain "hunter2"
    end

    it "names the scope mistake when a leaf value-taker returns before the fall-through" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SilentShapeRoot, ["-kfXY", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-k"
      result.stderr.should contain "option of"
      result.stderr.should_not contain "XY"
    end

    it "rejects an ancestor action flag applied as a leaf value-taker option" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ActionShadowRoot, ["--dump=secret", "opt"])
      result.exit_code.should eq 2
      result.stderr.should contain "--dump"
      result.stderr.should contain "option of"
      result.stderr.should_not contain "secret"
      result.stdout.should_not contain "DUMP FIRED"
    end

    it "names the scope mistake, not 'requires a value', for a bare ancestor action flag" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ActionShadowRoot, ["--dump", "opt"])
      result.exit_code.should eq 2
      result.stderr.should contain "--dump"
      result.stderr.should contain "option of"
      result.stderr.should_not contain "requires a value"
    end

    it "rejects an ancestor action flag applied as a leaf switch option" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ActionShadowRoot, ["--dump", "sw"])
      result.exit_code.should eq 2
      result.stderr.should contain "--dump"
      result.stderr.should contain "option of"
    end

    it "rejects an ancestor short action applied as a leaf switch" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ActionShadowRoot, ["-d", "sw"])
      result.exit_code.should eq 2
      result.stderr.should contain %(unknown option "-d")
      result.stdout.should_not contain "DUMP FIRED"
    end

    it "does not reinterpret a second parent switch as a leaf option value" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SilentShapeRoot, ["-ab", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain %(unknown option "-a")
      result.stderr.should contain "option of"
    end

    it "leaves a genuine post-verb positional intact" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ShapeRoot, ["pos", "--fast", "y"])
      result.exit_code.should eq 0
      result.stdout.should contain %(fast=true name="y")
    end
  end

  describe "symmetric out-of-scope diagnostics" do
    it "names the parent for its own long typed before the verb (case 1)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SymScopeApp, ["--dest", "x", "sub"])
      result.exit_code.should eq 2
      result.stderr.should contain "--dest"
      result.stderr.should contain "option of"
      result.stderr.should contain "Options are scoped to the command they follow"
    end

    it "names the parent for its own long typed after the verb (case 2)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SymScopeApp, ["sub", "--dest", "x"])
      result.exit_code.should eq 2
      result.stderr.should contain "--dest"
      result.stderr.should contain "option of"
      result.stderr.should contain "Options are scoped to the command they follow"
      result.stderr.should_not contain "did you mean"
    end

    it "names the parent for its own short typed after the verb (case 2 short)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SymScopeApp, ["sub", "-d", "x"])
      result.exit_code.should eq 2
      result.stderr.should contain "-d"
      result.stderr.should contain "option of"
      result.stderr.should contain "Options are scoped to the command they follow"
    end

    it "names the subcommand for its own long typed before the verb (case 3)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SymScopeApp, ["--level", "sub"])
      result.exit_code.should eq 2
      result.stderr.should contain "--level"
      result.stderr.should contain %(option of the "sub" subcommand)
      result.stderr.should contain "place it after"
      result.stderr.should_not contain "did you mean"
    end

    it "rejects an unknown long before its potential value prevents dispatch" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SymScopeApp, ["--level", "debug", "sub"])
      result.exit_code.should eq 2
      result.stderr.should contain %(unknown option "--level")
      result.stderr.should_not contain "debug"
    end

    it "names the subcommand for its own short typed before the verb (case 3 short)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SymScopeApp, ["-f", "sub"])
      result.exit_code.should eq 2
      result.stderr.should contain "-f"
      result.stderr.should contain %(option of the "sub" subcommand)
      result.stderr.should contain "place it after"
    end

    it "still suggests a correction for a genuine post-verb typo" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SymScopeApp, ["sub", "--levle"])
      result.exit_code.should eq 2
      result.stderr.should contain "did you mean"
      result.stderr.should contain "--level"
      result.stderr.should_not contain "option of"
      result.stderr.should_not contain "place it after"
    end

    it "names the registration verb, not the class-derived name, for case 3" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::AsMismatchApp, ["--level", "deploy"])
      result.exit_code.should eq 2
      result.stderr.should contain %(place it after "deploy")
      result.stderr.should contain %(option of the "deploy" subcommand)
      result.stderr.should_not contain "sym-scope-deploy"
    end

    it "names the registration verb for an out-of-scope parent option (case 2)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::AsMismatchApp, ["deploy", "--parentflag", "x"])
      result.exit_code.should eq 2
      result.stderr.should contain %(for "deploy")
      result.stderr.should contain "option of"
      result.stderr.should_not contain "sym-scope-deploy"
    end
  end

  describe "options outside the resolved path" do
    it "does not assume a child command from a lone flag" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SymScopeApp, ["--level=secret"])
      result.exit_code.should eq 2
      result.stderr.should contain %(unknown option "--level")
      result.stderr.should_not contain "secret"
      result.stderr.should_not contain "place it after"
    end
  end

  describe "short-compound diagnostics" do
    it "reports an unshared count flag before a subcommand as a scope error, not a count-flag error" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnsharedCountRoot, ["-v5", "child"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "-v"
      result.stderr.should contain "option of"
      result.stderr.should_not contain "count flag"
    end

    it "rejects a parent count as a leaf switch without reinterpreting the attached value" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CountVRoot, ["-v5", "child"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "-v"
      result.stderr.should contain "option of"
      result.stderr.should_not contain "-5"
    end

    it "names the flag rejecting an attached `=value` instead of `-=`" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::SwitchEq, ["-v=3"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "-v"
      result.stderr.should contain "takes no value"
      result.stderr.should_not contain "\"-=\""
    end

    it "reports `--=value` as a missing option name, not the `--` terminator" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ValueTaker, ["--=value"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "missing option name"
      result.stderr.should_not contain "unknown option \"--\""
    end
  end

  describe "malformed `=` and no-value flags redact the attached value" do
    it "drops the value in the `--=value` missing-name error, keeping `--=`" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::RedactProbe, ["--=hunter2"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "missing option name"
      result.stderr.should contain "--="
      result.stderr.should_not contain "hunter2"
    end

    it "drops the value on a mid-compound `=` after a switch, keeping the flag" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::RedactProbe, ["-s=hunter2"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "-s"
      result.stderr.should_not contain "hunter2"
    end

    it "drops the value on a leading `=` short compound, keeping `-=`" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::RedactProbe, ["-=hunter2"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "-="
      result.stderr.should_not contain "hunter2"
    end

    it "drops the value on a long action flag given `=value`, keeping the flag" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::RedactProbe, ["--dump=hunter2"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "--dump"
      result.stderr.should_not contain "hunter2"
    end

    it "drops the value on a short action flag given `=value`, keeping the flag" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::RedactProbe, ["-d=hunter2"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "-d"
      result.stderr.should_not contain "hunter2"
    end

    it "drops the attached value on a count flag, keeping the count-flag guidance" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::RedactProbe, ["-v=hunter2"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "`-v` is a count flag and takes no value. Use bare `-v` (repeat for higher counts: `-vvv`)."
      result.stderr.should_not contain "hunter2"
    end

    it "redacts a separate value on a mismatched flag" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::InlineOrphanRoot, ["-cd", "hunter2", "child"])
      result.exit_code.should eq 2
      result.stderr.should contain "-d"
      result.stderr.should_not contain "hunter2"
    end
  end

  describe "parse errors echo the user-typed form" do
    it "reports a long alias instead of the canonical long" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::Aliased, ["--num", "bad"])
      result.exit_code.should eq 2
      result.stderr.should contain "--num"
      result.stderr.should_not contain "--count"
    end

    it "reports an attached long alias" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::Aliased, ["--num=bad"])
      result.exit_code.should eq 2
      result.stderr.should contain "--num"
      result.stderr.should_not contain "--count"
    end

    it "reports the canonical long when that was typed" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::Aliased, ["--count", "bad"])
      result.exit_code.should eq 2
      result.stderr.should contain "--count"
    end

    it "reports different aliases independently" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::Aliased, ["--number", "bad"])
      result.stderr.should contain "--number"
      result.stderr.should_not contain "--num "
    end

    it "reports short names" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::Aliased, ["-n", "bad"])
      result.exit_code.should eq 2
      result.stderr.should contain "`-n`"
      result.stderr.should_not contain "--count"
    end

    it "reports attached short names" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::Aliased, ["-nbad"])
      result.exit_code.should eq 2
      result.stderr.should contain "`-n`"
    end

    it "reports env-var names for bad env values" do
      result = Faceplate::TestRunner.run(
        ParserMatcherBehaviorSpec::EnvBound,
        [] of String,
        env: {"PARSER_SERVICE_PORT" => "garbage"},
      )
      result.exit_code.should eq 2
      result.stderr.should contain "PARSER_SERVICE_PORT"
      result.stderr.should_not contain "--service-port"
    end

    it "reports short enum labels while surfacing choices" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::EnumAlias, ["-m", "weird"])
      result.exit_code.should eq 2
      result.stderr.should contain "-m"
      result.stderr.should contain "expected one of"
    end

    it "reports long enum aliases while surfacing choices" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::EnumAlias, ["--mode-name", "weird"])
      result.exit_code.should eq 2
      result.stderr.should contain "--mode-name"
      result.stderr.should contain "expected one of"
    end

    it "lists enum choices without leaking the internal type name or repeating the value" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::EnumAlias, ["-m", "weird"])
      result.exit_code.should eq 2
      result.stderr.should contain "expected one of"
      result.stderr.should_not contain "Unknown enum"
      result.stderr.should_not contain "ParserMatcherBehaviorSpec::Mode"
    end

    it "surfaces the value enum's choices for a Hash value-parse failure" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::HashEnumOpt, ["--mapping", "k=weird"])
      result.exit_code.should eq 2
      result.stderr.should contain "expected one of"
      result.stderr.should contain "fast"
      result.stderr.should contain "safe"
    end
  end

  describe "aliases in help and suggestions" do
    it "lists aliases alongside the canonical long" do
      out = ParserMatcherBehaviorSpec::AliasedHelp.format_help
      out.should contain "--count"
      out.should contain "--num"
      out.should contain "--number"
    end

    it "uses aliases as typo suggestion candidates" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::AliasedHelp, ["--numbre", "5"])
      result.exit_code.should eq 2
      result.stderr.should contain "did you mean"
      result.stderr.should match(/--num|--number/)
    end

    it "lists switch aliases with the negation form" do
      out = ParserMatcherBehaviorSpec::AliasedHelp.format_help
      out.should contain "--color"
      out.should contain "--colour"
      out.should contain "--no-color"
    end
  end

  describe "env and argv precedence" do
    it "lets argv override an invalid env value" do
      result = Faceplate::TestRunner.run(
        ParserMatcherBehaviorSpec::EnvVsArgv,
        ["--port", "123"],
        env: {"MATCHER_PORT" => "garbage"},
      )
      result.success?.should be_true
      result.stdout.should contain "port=123"
    end

    it "surfaces env errors when argv does not override" do
      result = Faceplate::TestRunner.run(
        ParserMatcherBehaviorSpec::EnvVsArgv,
        [] of String,
        env: {"MATCHER_PORT" => "garbage"},
      )
      result.exit_code.should eq 2
      result.stderr.should contain "MATCHER_PORT"
    end
  end

  describe "negative-looking positionals" do
    it "consumes integer-looking negatives as positionals" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::Negative, ["-1"])
      result.success?.should be_true
      result.stdout.should contain "n=-1"
    end

    it "keeps decimal-looking negatives on the positional path" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::Negative, ["-2.5"])
      result.exit_code.should eq 2
      result.stderr.should_not contain "unknown short option"
      result.stderr.should contain "invalid value"
    end
  end

  describe "dispatch-failure fallback parsing" do
    it "preserves unknown-option errors before help" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::FallbackRoot, ["--bogus", "--help", "bogus"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown option"
      result.stderr.should contain "--bogus"
    end

    it "does not fire help when it is a value-taker's value" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::FallbackRoot, ["--text", "--help", "bogus"])
      result.exit_code.should_not eq 0
      result.stdout.should_not contain "Usage"
    end

    it "ignores help after the unknown verb" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::FallbackRoot, ["bogus", "--help"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      result.stdout.should_not contain "Usage"
    end

    it "fires help inside compound shorts on dispatch failure" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::FallbackRoot, ["-vh", "bogus"])
      result.exit_code.should eq 0
      result.stdout.should contain "Usage"
    end

    it "does not misclassify value-taker values as unknown options" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ValueContextRoot, ["--name", "--bogus", "typo"])
      result.exit_code.should_not eq 0
      result.stderr.should_not contain "unknown option"
      result.stderr.should contain "unknown command"
    end

    it "walks every char in compound short scans" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::CompoundUnknownScan, ["-vZ", "bogus-verb"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "unknown short option"
      result.stderr.should contain "-Z"
      result.stderr.should_not contain "unknown command"
    end
  end

  describe "subcommand and option classification" do
    it "yields a bare value-taker's slot to a sibling verb (verb wins)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::HybridTarget, ["--target", "child"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "--target"
    end

    it "consumes a verb-looking value given inline (inline bypasses verb-collision)" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::HybridTarget, ["--target=child"])
      result.exit_code.should eq 0
      result.stdout.should contain "root target=\"child\""
    end

    it "still dispatches the child when no value-taker consumes it" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::HybridTarget, ["child"])
      result.exit_code.should eq 0
      result.stdout.should contain "child"
    end

    it "diagnoses unknown options before unknown commands" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnknownOptionRoot, ["--bogus", "value"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "unknown option"
      result.stderr.should contain "--bogus"
    end

    it "keeps hidden options out of typo suggestions" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::HiddenSuggestionRouter, ["--secret-confi"])
      result.exit_code.should_not eq 0
      result.stderr.should_not contain "secret-config"
    end

    it "quotes and escapes unknown tokens" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnknownOptionRoot, ["--bogus\nfake"])
      result.exit_code.should_not eq 0
      error_lines = result.stderr.lines.reject(&.empty?)
      error_lines.size.should eq 1
      error_lines[0].should contain "\\n"
    end

    it "strips attached values from dispatcher unknown-option errors" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnknownOptionRoot, ["--password=secret", "bogus-verb"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "--password"
      result.stderr.should_not contain "secret"
    end
  end

  describe "action-aware suggestions" do
    it "includes builtin action flags in dispatcher suggestions" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::ActionSuggestionRoot, ["--hlep", "bogus-verb"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "unknown option"
      result.stderr.should contain "--hlep"
      result.stderr.should contain "--help"
    end

    it "includes user action flags in matcher suggestions" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnifiedSuggestionApp, ["--dump-conf"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "--dump-config"
    end

    it "includes option aliases in matcher suggestions" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::UnifiedSuggestionApp, ["--mod"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "--mode"
    end
  end

  describe "digit short dispatch path" do
    it "errors on root-only digit shorts before the child verb" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::DigitRoot, ["-1", "child"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "-1"
      result.stdout.should_not contain "x=\"-1\""
    end

    it "keeps post-verb digit-looking tokens as child positionals" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::DigitRoot, ["child", "-1"])
      result.exit_code.should eq 0
      result.stdout.should contain "x=\"-1\""
    end

    it "surfaces the pre-verb digit-short error before help" do
      result = Faceplate::TestRunner.run(ParserMatcherBehaviorSpec::DigitRoot, ["-1", "child", "--help"])
      result.exit_code.should_not eq 0
      result.stdout.should_not contain "Usage:"
    end
  end
end

describe "command population" do
  describe "defaults" do
    it "leaves defaulted ivars at their declared default" do
      probe = populate(["in.yml"])
      probe.port.should eq 8080
      probe.host.should eq "0.0.0.0"
    end
  end

  describe "environment" do
    it "reads explicitly-env-bound fields" do
      probe = populate(["in.yml"], {"PROBE_PORT" => "7777"})
      probe.port.should eq 7777
    end

    it "reads other explicit env bindings" do
      probe = populate(["in.yml"], {"PROBE_HOST" => "1.2.3.4"})
      probe.host.should eq "1.2.3.4"
    end

    it "ignores env vars for fields without an `env:` binding" do
      probe = populate(["in.yml"], {"PROBE_LABEL" => "ignored"})
      probe.label.should be_nil
    end

    it "never reads env for positional arguments" do
      probe = populate(["in.yml"], {"PROBE_INPUT" => "wrong.yml"})
      probe.input.should eq Path.new("in.yml")
    end
  end

  describe "precedence" do
    it "lets argv override env" do
      probe = populate(["--port", "9000", "in.yml"], {"PROBE_PORT" => "7777"})
      probe.port.should eq 9000
    end

    it "lets env override defaults" do
      probe = populate(["in.yml"], {"PROBE_PORT" => "7777"})
      probe.port.should eq 7777
    end
  end

  describe "invalid env values" do
    it "raises on unrecovered bad env values" do
      expect_raises(Faceplate::ParseError, /DIRECT_SOURCES_PORT/) do
        ParserMatcherBehaviorSpec::DirectSourcesApp.parse([] of String, env: {"DIRECT_SOURCES_PORT" => "not-an-int"})
      end
    end

    it "leaves the field with the argv value when argv overrides bad env" do
      instance = ParserMatcherBehaviorSpec::DirectSourcesApp.parse(["--port", "123"], env: {"DIRECT_SOURCES_PORT" => "not-an-int"})
      instance.port.should eq 123
    end
  end
end
