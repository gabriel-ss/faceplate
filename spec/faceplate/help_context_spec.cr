require "../spec_helper"

module HelpContextSpec
  class Inner < Faceplate::Command
    description "Inner"

    def call : Int32?
      0
    end
  end

  class App < Faceplate::Command
    description "Outer"
    subcommand Inner, as: "go"

    def call : Int32?
      0
    end
  end

  class Child < Faceplate::Command
    description "Child"
    version "2.0"
    builtin_help subcommand: "help"
    builtin_version subcommand: "version"

    def call : Int32?
      0
    end
  end

  class ParentApp < Faceplate::Command
    description "Parent"
    version "1.0"
    subcommand Child, as: "sub"
    builtin_help subcommand: "help"
    builtin_version subcommand: "version"

    def call : Int32?
      0
    end
  end
end

describe "help / version registered-name and nesting context" do
  describe "registration-site canonical (as:)" do
    it "renders help for the registered name, not the class-derived name" do
      result = Faceplate::TestRunner.run(HelpContextSpec::App, ["go", "--help"])
      result.success?.should be_true
      result.stdout.should contain "go"
      result.stdout.should_not contain "inner"
    end
  end

  describe "nested `help` subcommand" do
    it "renders the *parent's* help, not the root's" do
      result = Faceplate::TestRunner.run(HelpContextSpec::ParentApp, ["sub", "help"])
      result.success?.should be_true
      result.stdout.should contain "Child"
    end

    it "root `help` still renders root's help" do
      result = Faceplate::TestRunner.run(HelpContextSpec::ParentApp, ["help"])
      result.success?.should be_true
      result.stdout.should contain "Parent"
    end
  end

  describe "nested `version` subcommand" do
    it "renders the parent's version, not the root's" do
      result = Faceplate::TestRunner.run(HelpContextSpec::ParentApp, ["sub", "version"])
      result.success?.should be_true
      result.stdout.chomp.should eq "2.0"
    end

    it "renders the root version for root-level `version`" do
      result = Faceplate::TestRunner.run(HelpContextSpec::ParentApp, ["version"])
      result.success?.should be_true
      result.stdout.chomp.should eq "1.0"
    end
  end
end
