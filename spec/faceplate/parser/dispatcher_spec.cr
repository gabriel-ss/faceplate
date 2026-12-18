require "../../spec_helper"

private class DispatchBuild < Faceplate::Command
  option target : String = "all"

  def call : Int32?
    0
  end
end

private class DispatchServer < Faceplate::Command
  option port : Int32 = 8080

  def call : Int32?
    0
  end
end

private class DispatchDbMigrate < Faceplate::Command
end

private class DispatchApp < Faceplate::Command
  subcommand DispatchBuild
  subcommand DispatchServer, aliases: %w[serve s]
  subcommand DispatchDbMigrate, as: "migrate"
end

private class DispatchCompoundRoot < Faceplate::Command
  flag verbose, short: "v"
  option output : String?, short: "o"
  subcommand DispatchBuild

  def call : Int32?
    0
  end
end

private class UnknownEqLeaf < Faceplate::Command
  def call : Int32?
    0
  end
end

private class StuckValueSub < Faceplate::Command
  def call : Int32?
    0
  end
end

private class StuckValueRoot < Faceplate::Command
  option port : Int32 = 0
  subcommand StuckValueSub, as: "sub"

  def call : Int32?
    0
  end
end

private class UnknownEqRoot < Faceplate::Command
  disable_builtins
  flag alpha, short: "a"
  subcommand UnknownEqLeaf, as: "leaf"

  def call : Int32?
    0
  end
end

private class CountVerbLeaf < Faceplate::Command
  def call : Int32?
    0
  end
end

private class CountVerbRoot < Faceplate::Command
  option level : Int32 = 0, short: "l", accumulate: true
  subcommand CountVerbLeaf, as: "sub"

  def call : Int32?
    0
  end
end

private class EqMalformedSub < Faceplate::Command
  disable_builtins
  flag quiet, short: "q"
  action :dump, short: "-D" do
  end

  def call : Int32?
    0
  end
end

private class EqMalformedRoot < Faceplate::Command
  disable_builtins
  flag quiet, short: "q"
  action :dump, short: "-D" do
  end
  subcommand EqMalformedSub, as: "sub"

  def call : Int32?
    0
  end
end

private class FwdRefParent < Faceplate::Command
  subcommand FwdRefChild, as: "kid"
end

private class FwdRefChild < Faceplate::Command
  def call : Int32?
    0
  end
end

private class FwdNameParent < Faceplate::Command
  subcommand FwdNameChild
end

private class FwdNameChild < Faceplate::Command
  name "later-name"

  def call : Int32?
    0
  end
end

module ShadowMod
  class ShadowLeaf < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class ShadowMid < Faceplate::Command
    subcommand ShadowLeaf, as: "leaf"
  end
end

private class ShadowRoot < Faceplate::Command
  subcommand ShadowMod::ShadowMid, as: "mid"
end

private class ShadowLeaf < Faceplate::Command
  subcommand ShadowRoot, as: "root"
end

module DispatcherBehaviorSpec
  class LeafWithPort < Faceplate::Command
    option port : Int32 = 8080

    def call : Int32?
      0
    end
  end

  class PortRoot < Faceplate::Command
    option port : Int32 = 8080
    subcommand LeafWithPort, as: "leaf"

    def call : Int32?
      0
    end
  end

  class DigitLeft < Faceplate::Command
    option count : Int32 = 0, short: "1"

    def call : Int32?
      0
    end
  end

  class DigitRight < Faceplate::Command
    argument target : String?

    def call : Int32?
      0
    end
  end

  class DigitRoot < Faceplate::Command
    subcommand DigitLeft, as: "left"
    subcommand DigitRight, as: "right"
  end

  class VerbLeft < Faceplate::Command
    option port : String?

    def call : Int32?
      0
    end
  end

  class VerbRight < Faceplate::Command
    option port : Bool = false

    def call : Int32?
      0
    end
  end

  class VerbRoot < Faceplate::Command
    subcommand VerbLeft, as: "left"
    subcommand VerbRight, as: "right"
  end

  class ResolvableSub < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class ResolvableRoot < Faceplate::Command
    subcommand ResolvableSub, as: "sub"

    def call : Int32?
      0
    end
  end

  class AncestorScopeLeaf < Faceplate::Command
    name "leaf"

    def call : Int32?
      0
    end
  end

  class AncestorScopeMid < Faceplate::Command
    name "mid"
    subcommand AncestorScopeLeaf, as: "leaf"
  end

  class AncestorScopeRoot < Faceplate::Command
    name "root"
    option dest : String?, short: "d"
    subcommand AncestorScopeMid, as: "mid"

    def call : Int32?
      0
    end
  end
end

describe Faceplate::Parser::Dispatcher do
  describe "single-level dispatch" do
    it "peels a single canonical verb off the front" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["dispatch-server", "--port", "9000"]).resolve
      result.leaf.should eq DispatchServer
      result.path.should eq [DispatchApp, DispatchServer]
      result.rest.should eq ["--port", "9000"]
    end

    it "peels an alias as well as the canonical" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["serve"]).resolve
      result.leaf.should eq DispatchServer
    end

    it "honors registration-site `as:` over the derived canonical" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["migrate"]).resolve
      result.leaf.should eq DispatchDbMigrate
    end

    it "raises with a Levenshtein hint when the first token does not match any subcommand" do
      err = expect_raises(Faceplate::ParseError, /unknown command/) do
        Faceplate::Parser::Dispatcher.new(DispatchApp, ["disptch-server"]).resolve
      end
      err.suggestion.should eq "dispatch-server"
    end

    it "treats an unknown verb as positional when the command declares no subcommands" do
      result = Faceplate::Parser::Dispatcher.new(DispatchBuild, ["pos1", "pos2"]).resolve
      result.leaf.should eq DispatchBuild
      result.rest.should eq ["pos1", "pos2"]
    end

    it "reports a malformed short compound by its flag, redacting the attached value" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(UnknownEqRoot, ["-a=hunter2", "bogus"]).resolve
      end
      err.message.not_nil!.should contain "-a"
      err.message.not_nil!.should_not contain "hunter2"
    end

    it "names the bare `-=` marker for a valueless malformed short, still redacting" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(UnknownEqRoot, ["-=secret", "bogus"]).resolve
      end
      err.message.not_nil!.should contain "-="
      err.message.not_nil!.should_not contain "secret"
    end

    it "reports `--=value` before an unknown verb as a missing option name, not `--`, redacting the value" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(UnknownEqRoot, ["--=hunter2", "bogus"]).resolve
      end
      err.message.not_nil!.should contain "missing option name"
      err.message.not_nil!.should contain "--="
      err.message.not_nil!.should_not contain %(unknown option "--")
      err.message.not_nil!.should_not contain "hunter2"
    end

    it "names a stray dash in a short compound before an unknown verb, not `--`" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(UnknownEqRoot, ["-a-x", "bogus"]).resolve
      end
      err.message.not_nil!.should contain "unexpected `-` in short compound"
      err.message.not_nil!.should_not contain %(unknown option "--")
    end

    it "returns the root when argv is empty" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, [] of String).resolve
      result.leaf.should eq DispatchApp
      result.rest.should be_empty
    end

    it "dispatches to a forward-referenced child (registered above its definition)" do
      FwdRefParent.resolve_subcommand("kid").should eq FwdRefChild
      result = Faceplate::Parser::Dispatcher.new(FwdRefParent, ["kid"]).resolve
      result.leaf.should eq FwdRefChild
      result.path.should eq [FwdRefParent, FwdRefChild]
    end

    it "honors a forward-referenced child's own `name` as the canonical" do
      FwdNameParent.resolve_subcommand("later-name").should eq FwdNameChild
      result = Faceplate::Parser::Dispatcher.new(FwdNameParent, ["later-name"]).resolve
      result.leaf.should eq FwdNameChild
    end

    it "does not fabricate a cycle when a class name is reused across scopes" do
      result = Faceplate::Parser::Dispatcher.new(ShadowRoot, ["mid", "leaf"]).resolve
      result.leaf.should eq ShadowMod::ShadowLeaf
      result.path.should eq [ShadowRoot, ShadowMod::ShadowMid, ShadowMod::ShadowLeaf]
      ShadowLeaf.resolve_subcommand("root").should eq ShadowRoot
    end

    it "passes option-like tokens through to rest while still peeling later verbs" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["--root-flag", "dispatch-server"]).resolve
      result.leaf.should eq DispatchServer
      result.rest.should eq ["--root-flag"]
    end
  end

  describe "schema integration" do
    it "exposes registered children via the schema" do
      sub_names = DispatchApp.schema.subcommands.map(&.canonical)
      sub_names.should eq %w[dispatch-build dispatch-server migrate]
    end

    it "carries declared aliases" do
      server = DispatchApp.schema.subcommands.find! { |subcommand| subcommand.canonical == "dispatch-server" }
      server.aliases.should eq %w[serve s]
    end

    it "carries the class_name for downstream tooling" do
      build = DispatchApp.schema.subcommands.find! { |subcommand| subcommand.canonical == "dispatch-build" }
      build.class_name.should eq "DispatchBuild"
    end
  end

  describe "resolve_subcommand" do
    it "returns the matching child class for canonical names" do
      DispatchApp.resolve_subcommand("dispatch-server").should eq DispatchServer
    end

    it "returns the matching child class for aliases" do
      DispatchApp.resolve_subcommand("s").should eq DispatchServer
    end

    it "returns nil for unknown names" do
      DispatchApp.resolve_subcommand("nonexistent").should be_nil
    end
  end

  describe "`--` end-of-options terminator" do
    it "stops subcommand resolution at `--`" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["--", "dispatch-build", "pos2"]).resolve
      result.leaf.should eq DispatchApp
      result.rest.should eq ["--", "dispatch-build", "pos2"]
    end

    it "still resolves subcommands that precede `--`" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["dispatch-server", "--", "extra"]).resolve
      result.leaf.should eq DispatchServer
      result.rest.should eq ["--", "extra"]
    end
  end

  describe "dash-looking option values" do
    it "consumes a dash-looking next token as the prior flag's value" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["dispatch-server", "--port", "--weird"]).resolve
      result.leaf.should eq DispatchServer
      result.rest.should eq ["--port", "--weird"]
    end

    it "still dispatches a subcommand placed AFTER a flag+dashy-value pair" do
      result = Faceplate::Parser::Dispatcher.new(DispatchCompoundRoot, ["--output", "-8080", "dispatch-build"]).resolve
      result.leaf.should eq DispatchBuild
      result.rest.should eq ["--output", "-8080"]
    end
  end

  describe "path_names" do
    it "tracks registration-site canonical names along the resolved chain" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["serve"]).resolve
      result.path_names.should eq ["dispatch-app", "dispatch-server"]
    end

    it "honors `as:` overrides" do
      result = Faceplate::Parser::Dispatcher.new(DispatchApp, ["migrate"]).resolve
      result.path_names.should eq ["dispatch-app", "migrate"]
    end
  end

  describe "compound short flags with trailing value-taker" do
    it "skips the next token when last compound short is value-taking" do
      result = Faceplate::Parser::Dispatcher.new(DispatchCompoundRoot,
        ["-vo", "myfile", "dispatch-build"]).resolve
      result.leaf.should eq DispatchBuild
      result.rest.should eq ["-vo", "myfile"]
    end

    it "does NOT skip the next token when value-taker is mid-compound" do
      result = Faceplate::Parser::Dispatcher.new(DispatchCompoundRoot,
        ["-ov", "dispatch-build"]).resolve
      result.leaf.should eq DispatchBuild
      result.rest.should eq ["-ov"]
    end
  end

  describe "value-taking options before verbs" do
    it "keeps the option value in rest and then dispatches the leaf" do
      result = Faceplate::Parser::Dispatcher.new(DispatcherBehaviorSpec::PortRoot,
        ["--port", "9000", "leaf"]).resolve
      result.leaf.should eq DispatcherBehaviorSpec::LeafWithPort
      result.rest.should eq ["--port", "9000"]
    end
  end

  describe "negative-looking tokens" do
    it "treats negative and positive non-verbs consistently" do
      expect_raises(Faceplate::ParseError, /unknown command/) do
        Faceplate::Parser::Dispatcher.new(DispatcherBehaviorSpec::PortRoot, ["-1", "leaf"]).resolve
      end
      expect_raises(Faceplate::ParseError, /unknown command/) do
        Faceplate::Parser::Dispatcher.new(DispatcherBehaviorSpec::PortRoot, ["1", "leaf"]).resolve
      end
    end
  end

  describe "digit-short scoping" do
    it "keeps negative-looking tokens positional when only a child defines the digit short" do
      expect_raises(Faceplate::ParseError, /unknown command "-1"/) do
        Faceplate::Parser::Dispatcher.new(DispatcherBehaviorSpec::DigitRoot, ["-1", "right"]).resolve
      end
    end
  end

  describe "count-flag before an unknown verb" do
    it "names the short count-flag mistake, not the verb (`-l3 bogus`)" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(CountVerbRoot, ["-l3", "bogus"]).resolve
      end
      err.message.not_nil!.should contain "count flag"
      err.message.not_nil!.should_not contain "unknown command"
    end

    it "names the long count-flag mistake, not the verb (`--level=3 bogus`)" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(CountVerbRoot, ["--level=3", "bogus"]).resolve
      end
      err.message.not_nil!.should contain "count flag"
      err.message.not_nil!.should_not contain "unknown command"
    end
  end

  describe "sibling verb handling" do
    it "does not let a sibling value-taking option steal a sibling verb" do
      result = Faceplate::Parser::Dispatcher.new(DispatcherBehaviorSpec::VerbRoot, ["--port", "right"]).resolve
      result.leaf.should eq DispatcherBehaviorSpec::VerbRight
      result.rest.should eq ["--port"]
    end
  end

  describe "validated resolve_subcommand path" do
    it "returns the registered class for canonical names" do
      DispatcherBehaviorSpec::ResolvableRoot.resolve_subcommand("sub").should eq DispatcherBehaviorSpec::ResolvableSub
    end

    it "returns nil for unknown names" do
      DispatcherBehaviorSpec::ResolvableRoot.resolve_subcommand("nope").should be_nil
    end
  end

  describe "option diagnostics before an unknown verb" do
    it "reports the option rather than disclosing its potential value" do
      err = expect_raises(Faceplate::ParseError, /unknown option "--target"/) do
        Faceplate::Parser::Dispatcher.new(DispatchApp, ["--target", "secret", "dispatch-build"]).resolve
      end
      err.message.not_nil!.should_not contain "secret"
    end

    it "limits suggestions to the current command" do
      err = expect_raises(Faceplate::ParseError, /unknown option "--targt"/) do
        Faceplate::Parser::Dispatcher.new(DispatchApp, ["--targt", "x"]).resolve
      end
      err.suggestion.should be_nil
    end

    it "retains only the prefix tokens and resolved path for the builtin scan" do
      dispatcher = Faceplate::Parser::Dispatcher.new(DispatcherBehaviorSpec::AncestorScopeRoot, ["mid", "-h", "bogus", "--version"])
      expect_raises(Faceplate::ParseError, /unknown command/) { dispatcher.resolve }
      dispatcher.result.tokens.map(&.raw).should eq ["mid", "-h"]
      dispatcher.result.rest.should eq ["-h"]
      dispatcher.result.leaf.should eq DispatcherBehaviorSpec::AncestorScopeMid
    end

    it "names an ANCESTOR-owned short even when an unknown verb follows it" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(DispatcherBehaviorSpec::AncestorScopeRoot, ["mid", "-d", "x"]).resolve
      end
      err.message.not_nil!.should contain %(for "mid")
      err.message.not_nil!.should contain %(it's an option of "root")
      err.message.not_nil!.should contain "Options are scoped"
    end

    it "names an ANCESTOR-owned long even when an unknown verb follows it" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(DispatcherBehaviorSpec::AncestorScopeRoot, ["mid", "--dest", "x"]).resolve
      end
      err.message.not_nil!.should contain %(it's an option of "root")
      err.message.not_nil!.should contain "Options are scoped"
    end
  end

  describe "malformed `=` on a bound short before an unknown verb" do
    it "reports a bound switch short as `takes no value`, not a misplaced-flag error" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(EqMalformedRoot, ["-q=x", "bogus"]).resolve
      end
      err.message.not_nil!.should eq "option `-q` takes no value (unexpected `=` in `-q=`)"
      err.message.not_nil!.should_not contain "option of"
      err.message.not_nil!.should_not contain "place it after"
    end

    it "reports a bound action short as `action flag`, not a misplaced-flag error" do
      err = expect_raises(Faceplate::ParseError) do
        Faceplate::Parser::Dispatcher.new(EqMalformedRoot, ["-D=x", "bogus"]).resolve
      end
      err.message.not_nil!.should eq "action flag `-D` takes no value; drop the `=value`"
      err.message.not_nil!.should_not contain "option of"
    end
  end

  describe "value slot after a stuck unknown-verb positional" do
    it "keeps the option's value slot instead of yielding it to a non-descending verb" do
      lexed = Faceplate::Parser::Lexer.lex(StuckValueRoot, ["bogus", "--port", "sub"])
      lexed.tokens[1].kind.long?.should be_true
      value_tok = lexed.tokens[2]
      value_tok.kind.value?.should be_true
      value_tok.raw.should eq "sub"
    end
  end
end
