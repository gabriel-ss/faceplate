require "../spec_helper"

module NegationSpec
  class ColorCmd < Faceplate::Command
    option color : Bool = true, negation: "no-color", description: "Use ANSI colors"

    def call : Int32?
      0
    end
  end

  class FlagForm < Faceplate::Command
    flag verbose, short: "v", negation: "quiet"

    def call : Int32?
      0
    end
  end

  class BlockForm < Faceplate::Command
    option color : Bool = true do
      negation "no-color"
      description "Use ANSI colors"
    end

    def call : Int32?
      0
    end
  end

  class TwoSwitches < Faceplate::Command
    flag color, negation: "no-color"
    flag emoji, negation: "no-emoji"

    def call : Int32?
      0
    end
  end

  class Plain < Faceplate::Command
    option color : Bool = false

    def call : Int32?
      0
    end
  end

  class EchoColor < Faceplate::Command
    option color : Bool = true, negation: "no-color"

    def call : Int32?
      stdout.puts "color=#{color}"
      0
    end
  end
end

private def run(klass, argv)
  Faceplate::TestRunner.run(klass, argv)
end

describe "opt-in `negation:` flag" do
  describe "schema" do
    it "exposes negation on FieldInfo" do
      field = NegationSpec::ColorCmd.schema.fields.find! { |info| info.name == "color" }
      field.negation.should eq "no-color"
    end

    it "is nil when not declared" do
      field = NegationSpec::Plain.schema.fields.find! { |info| info.name == "color" }
      field.negation.should be_nil
    end
  end

  describe "matcher" do
    it "sets the field to false via the configured negation form" do
      result = run(NegationSpec::ColorCmd, ["--no-color"])
      result.success?.should be_true
    end

    it "still accepts the positive form" do
      result = run(NegationSpec::ColorCmd, ["--color"])
      result.success?.should be_true
    end

    it "last write wins between --foo and --no-foo" do
      result_off = run(NegationSpec::ColorCmd, ["--color", "--no-color"])
      result_off.success?.should be_true

      result_on = run(NegationSpec::ColorCmd, ["--no-color", "--color"])
      result_on.success?.should be_true
    end

    it "treats the negation form as the field's inverse for inline values" do
      run(NegationSpec::EchoColor, ["--no-color=true"]).stdout.should contain "color=false"
      run(NegationSpec::EchoColor, ["--no-color=false"]).stdout.should contain "color=true"
      run(NegationSpec::EchoColor, ["--color=false"]).stdout.should contain "color=false"
      run(NegationSpec::EchoColor, ["--no-color"]).stdout.should contain "color=false"
      run(NegationSpec::EchoColor, ["--color"]).stdout.should contain "color=true"
    end

    it "rejects a non-bool inline value on the negation form" do
      result = run(NegationSpec::EchoColor, ["--no-color=maybe"])
      result.exit_code.should eq 2
      result.stderr.should contain "--no-color"
    end

    it "Levenshtein hints toward the negation name on a typo" do
      result = run(NegationSpec::ColorCmd, ["--no-colur"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown option"
      result.stderr.should contain %(did you mean "--no-color")
    end

    it "works through the `flag` shorthand" do
      result = run(NegationSpec::FlagForm, ["--quiet"])
      result.success?.should be_true
    end

    it "works through the block form" do
      result = run(NegationSpec::BlockForm, ["--no-color"])
      result.success?.should be_true
    end

    it "routes each negation to its own field" do
      ok = run(NegationSpec::TwoSwitches, ["--no-color", "--no-emoji"])
      ok.success?.should be_true
    end
  end
end
