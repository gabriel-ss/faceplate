require "../spec_helper"

module CommandGroupSpec
  class RunCmd < Faceplate::Command
    description "Run a task"

    def call : Int32?
      0
    end
  end

  class ValidateCmd < Faceplate::Command
    description "Validate input"

    def call : Int32?
      0
    end
  end

  class DbCmd < Faceplate::Command
    description "Database ops"

    def call : Int32?
      0
    end
  end

  class EchoCmd < Faceplate::Command
    description "Read from stdin"

    def call : Int32?
      0
    end
  end

  class Mixed < Faceplate::Command
    description "Mixed-grouping demo"
    subcommand RunCmd, as: "run", group: "Workflow"
    subcommand ValidateCmd, as: "validate", group: "Workflow"
    subcommand DbCmd, as: "db", group: "Infrastructure"
    subcommand EchoCmd, as: "echo"

    def call : Int32?
      0
    end
  end

  class AllUngrouped < Faceplate::Command
    description "All ungrouped"
    subcommand RunCmd, as: "run-u"
    subcommand DbCmd, as: "db-u"

    def call : Int32?
      0
    end
  end

  class AllGrouped < Faceplate::Command
    description "All grouped"
    subcommand RunCmd, as: "run-g", group: "Workflow"
    subcommand DbCmd, as: "db-g", group: "Infrastructure"

    def call : Int32?
      0
    end
  end
end

private def run(klass, argv)
  Faceplate::TestRunner.run(klass, argv)
end

describe "command grouping" do
  describe "schema" do
    it "exposes group on SubcommandInfo when set" do
      sub = CommandGroupSpec::Mixed.schema.subcommands.find! { |s| s.canonical == "run" }
      sub.group.should eq "Workflow"
    end

    it "leaves group nil for unmarked subcommands" do
      sub = CommandGroupSpec::Mixed.schema.subcommands.find! { |s| s.canonical == "echo" }
      sub.group.should be_nil
    end
  end

  describe "help rendering" do
    it "shows the Commands header once and each group label once" do
      result = run(CommandGroupSpec::Mixed, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Commands:"
      result.stdout.should contain "Workflow:"
      result.stdout.should contain "Infrastructure:"
    end

    it "renders ungrouped subcommands BEFORE the first group heading" do
      result = run(CommandGroupSpec::Mixed, ["--help"])
      cmds_idx = result.stdout.index("Commands:").not_nil!
      echo_idx = result.stdout.index("echo", cmds_idx).not_nil!
      workflow_idx = result.stdout.index("Workflow:", cmds_idx).not_nil!
      echo_idx.should be < workflow_idx
    end

    it "preserves declaration order of groups (Workflow before Infrastructure)" do
      result = run(CommandGroupSpec::Mixed, ["--help"])
      workflow_idx = result.stdout.index("Workflow:").not_nil!
      infra_idx = result.stdout.index("Infrastructure:").not_nil!
      workflow_idx.should be < infra_idx
    end

    it "lists each subcommand under its declared group" do
      result = run(CommandGroupSpec::Mixed, ["--help"])
      workflow_idx = result.stdout.index("Workflow:").not_nil!
      run_idx = result.stdout.index("run", workflow_idx).not_nil!
      validate_idx = result.stdout.index("validate", workflow_idx).not_nil!
      infra_idx = result.stdout.index("Infrastructure:").not_nil!
      db_idx = result.stdout.index("db", infra_idx).not_nil!
      run_idx.should be < infra_idx
      validate_idx.should be < infra_idx
      db_idx.should be > infra_idx
    end
  end

  describe "docs rendering" do
    it "groups subcommands under their labels, ungrouped first, in declaration order" do
      out = Faceplate::Generators::Docs.render(CommandGroupSpec::Mixed)
      out.should contain "Workflow"
      out.should contain "Infrastructure"
      echo_idx = out.index("echo").not_nil!
      workflow_idx = out.index("Workflow").not_nil!
      infra_idx = out.index("Infrastructure").not_nil!
      echo_idx.should be < workflow_idx
      workflow_idx.should be < infra_idx
    end
  end

  describe "man rendering" do
    it "groups subcommands under their labels, ungrouped first, in declaration order" do
      out = Faceplate::Generators::Man.render(CommandGroupSpec::Mixed)
      out.should contain "Workflow"
      out.should contain "Infrastructure"
      echo_idx = out.index("echo").not_nil!
      workflow_idx = out.index("Workflow").not_nil!
      infra_idx = out.index("Infrastructure").not_nil!
      echo_idx.should be < workflow_idx
      workflow_idx.should be < infra_idx
    end
  end

  describe "all-ungrouped fallthrough" do
    it "renders no group sub-headings when nothing opts in" do
      result = run(CommandGroupSpec::AllUngrouped, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "Commands:"
      result.stdout.should contain "run-u"
      result.stdout.should contain "db-u"
      result.stdout.should_not contain "Workflow:"
      result.stdout.should_not contain "Infrastructure:"
    end
  end

  describe "all-grouped layout" do
    it "renders the first group heading directly under Commands: with no dangling blank line" do
      result = run(CommandGroupSpec::AllGrouped, ["--help"])
      result.success?.should be_true
      cmds_idx = result.stdout.index("Commands:").not_nil!
      wf_idx = result.stdout.index("Workflow:", cmds_idx).not_nil!
      result.stdout[cmds_idx...wf_idx].should_not contain "\n\n"
    end

    it "still separates one group from the next with a blank line" do
      result = run(CommandGroupSpec::AllGrouped, ["--help"])
      wf_idx = result.stdout.index("Workflow:").not_nil!
      infra_idx = result.stdout.index("Infrastructure:", wf_idx).not_nil!
      result.stdout[wf_idx...infra_idx].should contain "\n\n"
    end
  end
end
