require "../spec_helper"

module RequiresSpec
  class Compress < Faceplate::Command
    option compress : Bool = false
    option compress_level : Int32?, requires: "compress"

    def call : Int32?
      0
    end
  end

  class MultiRequires < Faceplate::Command
    option a : Bool = false
    option b : Bool = false
    option c : String?, requires: ["a", "b"]

    def call : Int32?
      0
    end
  end

  class BlockForm < Faceplate::Command
    option base : Bool = false
    option extension : String? do
      requires "base"
    end

    def call : Int32?
      0
    end
  end

  class EnvRequirer < Faceplate::Command
    option base : Bool = false
    option ext : String?, env: "EXT", requires: "base"

    def call : Int32?
      0
    end
  end

  class LongOverride < Faceplate::Command
    option endpoint : String?, long: "url"
    option secret_key : String?, long: "secret", requires: "endpoint"

    def call : Int32?
      0
    end
  end

  class SchemaProbe < Faceplate::Command
    option a : Bool = false
    option b : String?, requires: "a"

    def call : Int32?
      0
    end
  end

  class DeleteRequiresConfirm < Faceplate::Command
    flag delete, requires: "confirm"
    flag confirm

    def call : Int32?
      0
    end
  end

  class TwoRequirers < Faceplate::Command
    option first : String?, requires: ["alpha", "beta"]
    option second : String?, requires: "alpha"
    flag alpha
    flag beta

    def call : Int32?
      0
    end
  end

  class CountRequired < Faceplate::Command
    option trigger : String?, requires: "vcount"
    option vcount : Int32 = 0, short: "v", accumulate: true

    def call : Int32?
      0
    end
  end
end

private def run(klass, argv, env = {} of String => String)
  Faceplate::TestRunner.run(klass, argv, env: env)
end

describe "per-flag `requires:` constraint" do
  describe "schema" do
    it "exposes requires : Array(String) on FieldInfo" do
      field = RequiresSpec::SchemaProbe.schema.fields.find! { |candidate| candidate.name == "b" }
      field.requires.should eq ["a"]
    end

    it "is empty for fields without the constraint" do
      field = RequiresSpec::SchemaProbe.schema.fields.find! { |candidate| candidate.name == "a" }
      field.requires.should be_empty
    end
  end

  describe "single-name requires" do
    it "passes when the required field is set" do
      result = run(RequiresSpec::Compress, ["--compress", "--compress-level", "9"])
      result.success?.should be_true
    end

    it "fails when the required field is unset" do
      result = run(RequiresSpec::Compress, ["--compress-level", "9"])
      result.exit_code.should eq 2
      result.stderr.should contain "--compress-level"
      result.stderr.should contain "requires"
      result.stderr.should contain "--compress"
    end

    it "passes when the requirer itself is unset (no check fires)" do
      result = run(RequiresSpec::Compress, [] of String)
      result.success?.should be_true
    end

    it "treats a count target as unset until it is incremented above zero" do
      unset = run(RequiresSpec::CountRequired, ["--trigger", "x"])
      unset.exit_code.should eq 2
      unset.stderr.should contain "requires"

      set = run(RequiresSpec::CountRequired, ["--trigger", "x", "-v"])
      set.success?.should be_true
    end
  end

  describe "array form" do
    it "passes only when all listed names are set" do
      result = run(RequiresSpec::MultiRequires, ["--a", "--b", "--c", "x"])
      result.success?.should be_true
    end

    it "fails when one of the requireds is missing" do
      result = run(RequiresSpec::MultiRequires, ["--a", "--c", "x"])
      result.exit_code.should eq 2
      result.stderr.should contain "requires"
      result.stderr.should contain "--b"
    end

    it "fails when none of the requireds are set" do
      result = run(RequiresSpec::MultiRequires, ["--c", "x"])
      result.exit_code.should eq 2
      result.stderr.should contain "requires"
    end
  end

  describe "violation order" do
    it "reports requirers in declaration order and each one's targets in listed order" do
      run(RequiresSpec::TwoRequirers, ["--second", "s", "--first", "f"]).stderr.should contain "option `--first` requires `--alpha`\n"
      run(RequiresSpec::TwoRequirers, ["--second", "s", "--first", "f", "--alpha"]).stderr.should contain "option `--first` requires `--beta`\n"
      run(RequiresSpec::TwoRequirers, ["--second", "s", "--beta"]).stderr.should contain "option `--second` requires `--alpha`\n"
    end
  end

  describe "block-form `requires`" do
    it "is equivalent to the kwarg form" do
      ok = run(RequiresSpec::BlockForm, ["--base", "--extension", "x"])
      ok.success?.should be_true

      fail = run(RequiresSpec::BlockForm, ["--extension", "x"])
      fail.exit_code.should eq 2
      fail.stderr.should contain "requires"
    end
  end

  describe "labels honor `long:` overrides" do
    it "error message uses the configured `--url` / `--secret`, not the ivar names" do
      result = run(RequiresSpec::LongOverride, ["--secret", "k"])
      result.exit_code.should eq 2
      result.stderr.should contain "--secret"
      result.stderr.should contain "--url"
      result.stderr.should_not contain "--endpoint"
      result.stderr.should_not contain "--secret-key"
    end
  end

  describe "source semantics" do
    it "env-set requirer triggers the check the same as argv" do
      result = run(RequiresSpec::EnvRequirer, [] of String, env: {"EXT" => "x"})
      result.exit_code.should eq 2
      result.stderr.should contain "requires"
      result.stderr.should contain "--base"
    end

    it "argv beats env for the required side too (no double-check confusion)" do
      result = run(RequiresSpec::EnvRequirer, ["--base"], env: {"EXT" => "x"})
      result.success?.should be_true
    end

    it "defaults alone never trigger the check" do
      result = run(RequiresSpec::EnvRequirer, [] of String)
      result.success?.should be_true
    end
  end

  describe "Bool source-state semantics" do
    it "passes when both Bool fields are truthy" do
      result = run(RequiresSpec::DeleteRequiresConfirm, ["--delete", "--confirm"])
      result.success?.should be_true
    end

    it "fails when the required Bool is explicitly false" do
      result = run(RequiresSpec::DeleteRequiresConfirm, ["--delete", "--confirm=false"])
      result.exit_code.should eq 2
      result.stderr.should contain "requires"
    end

    it "does not fire when the requiring Bool is false" do
      result = run(RequiresSpec::DeleteRequiresConfirm, ["--delete=false"])
      result.success?.should be_true
    end
  end
end
