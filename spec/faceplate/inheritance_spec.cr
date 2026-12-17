require "../spec_helper"

module InheritanceSpec
  class Parent < Faceplate::Command
    option foo : Int32 = 1, short: "f", description: "Parent's foo"

    group :pair, require: :together do
      option a : String?
      option b : String?
    end

    before { stderr.puts "[parent before]" }
    after { stderr.puts "[parent after]" }

    def call : Int32?
      0
    end
  end

  class Child < Parent
    option bar : Int32 = 2, description: "Child's bar"

    before { stderr.puts "[child before]" }
    after { stderr.puts "[child after]" }

    def call : Int32?
      stdout.puts "foo=#{foo} bar=#{bar}"
      0
    end
  end

  class GroupedChild < Parent
    group :mode, require: :exactly_one do
      flag fast
      flag safe
    end

    def call : Int32?
      0
    end
  end

  class Grandchild < Child
    before { stderr.puts "[grandchild before]" }
    after { stderr.puts "[grandchild after]" }
  end

  class TeardownBase < Faceplate::Command
    after { stderr.puts "[base teardown]" }
  end

  class TeardownLeaf < TeardownBase
    after { raise ::Faceplate::Exit.new(42) }

    def call : Int32?
      0
    end
  end

  abstract class AbstractBase < Faceplate::Command
    option verbose : Bool = false, short: "v"
    before { stderr.puts "[abstract before]" }
  end

  class Leaf < AbstractBase
    argument target : String

    def call : Int32?
      stdout.puts "verbose=#{verbose?} target=#{target}"
      0
    end
  end

  class SubChild < Faceplate::Command
    description "Inherited subcommand"

    def call : Int32?
      stdout.puts "subchild ran"
      0
    end
  end

  class SubParent < Faceplate::Command
    subcommand SubChild, as: "go"

    def call : Int32?
      0
    end
  end

  class SubGrandchild < SubParent
    def call : Int32?
      stdout.puts "grandchild ran"
      0
    end
  end

  abstract class AbstractBare < Faceplate::Command
    disable_builtins
  end

  class ConcreteBare < AbstractBare
    def call : Int32?
      0
    end
  end

  abstract class BaseWithCompletion < Faceplate::Command
    builtin_completion
  end

  class LeafWithCompletion < BaseWithCompletion
    def call : Int32?
      0
    end
  end

  abstract class BaseWithArgHelp < Faceplate::Command
    argument help : String, description: "User help"
  end

  class LeafArgHelp < BaseWithArgHelp
    def call : Int32?
      stdout.puts "arg-help=#{help}"
      0
    end
  end

  class MetadataBase < Faceplate::Command
    name "base-name"
    aliases "bn"
    description "Base desc"

    def call : Int32?
      0
    end
  end

  class MetadataChild < MetadataBase
  end

  class MetadataRoot < Faceplate::Command
    subcommand MetadataChild

    def call : Int32?
      0
    end
  end

  class OverrideBase < Faceplate::Command
    description "Base desc"
    version "1.0.0"

    def call : Int32?
      0
    end
  end

  class OverrideChild < OverrideBase
    description "Child desc"
    version "2.0.0"

    def call : Int32?
      0
    end
  end

  module NamespaceA
    class Build < Faceplate::Command
      def call : Int32?
        0
      end
    end

    class Root < Faceplate::Command
      subcommand Build

      def call : Int32?
        0
      end
    end
  end

  module NamespaceB
    class CLI < Faceplate::Command
      subcommand NamespaceA::Root

      def call : Int32?
        0
      end
    end
  end
end

describe "inheritance from Faceplate::Command subclasses" do
  describe "concrete-from-concrete" do
    it "inherits options, accessors, and surfaces them in --help" do
      help = Faceplate::TestRunner.run(InheritanceSpec::Child, ["--help"])
      help.success?.should be_true
      help.stdout.should contain "--foo"
      help.stdout.should contain "--bar"
      help.stdout.should contain "--help"
    end

    it "fires hooks with outer-wraps-inner semantics" do
      r = Faceplate::TestRunner.run(InheritanceSpec::Child, ["-f", "5", "--bar", "7"])
      r.success?.should be_true
      r.stdout.should contain "foo=5 bar=7"
      lines = r.stderr.lines
      lines.should eq ["[parent before]", "[child before]", "[child after]", "[parent after]"]
    end

    it "keeps before root-first and after leaf-first across three levels" do
      r = Faceplate::TestRunner.run(InheritanceSpec::Grandchild, ["-f", "5", "--bar", "7"])
      r.success?.should be_true
      r.stderr.lines.should eq [
        "[parent before]", "[child before]", "[grandchild before]",
        "[grandchild after]", "[child after]", "[parent after]",
      ]
    end

    it "runs an ancestor's after hook even when a leaf's after raises a sentinel" do
      r = Faceplate::TestRunner.run(InheritanceSpec::TeardownLeaf, [] of String)
      r.exit_code.should eq 42
      r.stderr.should contain "[base teardown]"
    end

    it "inherits group constraints from the parent" do
      r = Faceplate::TestRunner.run(InheritanceSpec::Child, ["--a", "x"])
      r.exit_code.should eq 2
      r.stderr.should contain "group `pair`"
      r.stderr.should contain "together"
    end

    it "checks inherited groups before the child's own, reporting the first violation" do
      r = Faceplate::TestRunner.run(InheritanceSpec::GroupedChild, ["--b", "x"])
      r.exit_code.should eq 2
      r.stderr.should contain "group `pair` requires all of --a, --b together (set: --b)"
      r.stderr.should_not contain "group `mode`"

      r = Faceplate::TestRunner.run(InheritanceSpec::GroupedChild, ["--a", "x", "--b", "y"])
      r.exit_code.should eq 2
      r.stderr.should contain "group `mode` requires exactly one of --fast, --safe (none were set)"
    end

    it "exposes inherited options via the schema" do
      names = InheritanceSpec::Child.schema.fields.map(&.name)
      names.should contain "foo"
      names.should contain "bar"
      action_names = InheritanceSpec::Child.schema.actions.map(&.name)
      action_names.should contain "help"
    end

    it "does NOT re-emit inherited help / version actions" do
      InheritanceSpec::Child.schema.actions.count { |a| a.name == "help" }.should eq 1
      InheritanceSpec::Child.schema.actions.count { |a| a.name == "version" }.should eq 1
    end
  end

  describe "abstract intermediate" do
    it "leaf inherits options, hooks, and emits its own builtins" do
      r = Faceplate::TestRunner.run(InheritanceSpec::Leaf, ["-v", "hello"])
      r.success?.should be_true
      r.stdout.should contain "verbose=true target=hello"
      r.stderr.should contain "[abstract before]"
    end

    it "--help works on the leaf and surfaces inherited options" do
      help = Faceplate::TestRunner.run(InheritanceSpec::Leaf, ["--help"])
      help.success?.should be_true
      help.stdout.should contain "--verbose"
      help.stdout.should contain "<TARGET>"
      help.stdout.should contain "--help"
    end
  end

  describe "subcommand inheritance" do
    it "inherited subcommands dispatch through the child" do
      r = Faceplate::TestRunner.run(InheritanceSpec::SubGrandchild, ["go"])
      r.success?.should be_true
      r.stdout.should contain "subchild ran"
    end

    it "schema lists inherited subcommands" do
      names = InheritanceSpec::SubGrandchild.schema.subcommands.map(&.canonical)
      names.should contain "go"
    end
  end

  describe "inherited builtin configuration" do
    it "cascades disable_builtins from abstract bases" do
      options = InheritanceSpec::ConcreteBare.schema.options.map(&.long)
      options.should_not contain "help"
      options.should_not contain "version"
    end

    it "inherits builtin_completion from abstract bases" do
      options = InheritanceSpec::LeafWithCompletion.schema.options.map(&.long)
      options.should contain "generate-completion"
    end
  end

  describe "builtin name shadowing through arguments" do
    it "lets an inherited argument named help suppress builtin field emission" do
      result = Faceplate::TestRunner.run(InheritanceSpec::LeafArgHelp, ["docs"])
      result.success?.should be_true
      result.stdout.should contain "arg-help=docs"
    end
  end

  describe "inherited subcommand metadata" do
    it "resolves inherited name, aliases, and description" do
      sub = InheritanceSpec::MetadataRoot.schema.subcommands.first
      sub.canonical.should eq "base-name"
      sub.aliases.should contain "bn"
      sub.description.should eq "Base desc"
    end
  end

  describe "namespaced subcommand trees" do
    it "walks subcommand registrations across namespaces" do
      InheritanceSpec::NamespaceB::CLI.schema.subcommands.map(&.canonical).should contain "root"
    end
  end

  describe "overriding inherited meta" do
    it "lets a subclass redeclare describe/version over an ancestor" do
      InheritanceSpec::OverrideChild.faceplate_description.should eq "Child desc"
      InheritanceSpec::OverrideChild.faceplate_version.should eq "2.0.0"
      InheritanceSpec::OverrideBase.faceplate_description.should eq "Base desc"
      InheritanceSpec::OverrideBase.faceplate_version.should eq "1.0.0"
    end
  end
end
