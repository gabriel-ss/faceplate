require "../spec_helper"

module CountSpec
  class App < Faceplate::Command
    option verbosity : Int32 = 0, short: "v", env: "VERBOSITY",
      accumulate: true, description: "Verbosity (-v, -vv, -vvv)"

    option ratio : Int32 = 1

    def call : Int32?
      stdout.puts "verbosity=#{verbosity} ratio=#{ratio}"
      0
    end
  end

  class BlockForm < Faceplate::Command
    option verbosity : Int32 = 0, short: "v" do
      accumulate true
    end

    def call : Int32?
      stdout.puts "verbosity=#{verbosity}"
      0
    end
  end

  class Unsigned < Faceplate::Command
    option count : UInt32 = 0, short: "n", accumulate: true

    def call : Int32?
      stdout.puts "count=#{count}"
      0
    end
  end

  class TinyVerbose < Faceplate::Command
    option v : Int8 = 0_i8, short: "v", accumulate: true

    def call : Int32?
      stdout.puts "v=#{v}"
      0
    end
  end

  class TinyAccum < Faceplate::Command
    option v : Int8 = 0_i8, short: "v", aliases: %w[verbose], env: "TINY_ACCUM_V", accumulate: true

    def call : Int32?
      0
    end
  end

  class NoShortCount < Faceplate::Command
    option verbosity : Int32 = 0, accumulate: true

    def call : Int32?
      0
    end
  end

  class CountRequires < Faceplate::Command
    option verbose : Int32 = 0, short: "v", accumulate: true, requires: %w[log]
    option log : String?

    def call : Int32?
      0
    end
  end

  class CountGroup < Faceplate::Command
    group :flags, require: :at_least_one do
      option verbose : Int32 = 0, accumulate: true, env: "COUNT_GROUP_VERBOSE"
      option config : String?
    end

    def call : Int32?
      0
    end
  end

  class BoundNonLetterShort < Faceplate::Command
    option verbosity : Int32 = 0, short: "v", accumulate: true
    option one : Bool = false, short: "1"

    def call : Int32?
      stdout.puts "verbosity=#{verbosity} one=#{one}"
      0
    end
  end
end

private def run(klass, argv, env = {} of String => String)
  Faceplate::TestRunner.run(klass, argv, env: env)
end

describe "count flags (`accumulate: true`)" do
  describe "schema" do
    it "exposes accumulate? on FieldInfo" do
      field = CountSpec::App.schema.fields.find! { |candidate| candidate.name == "verbosity" }
      field.accumulate?.should be_true
    end

    it "is false for non-accumulate fields" do
      field = CountSpec::App.schema.fields.find! { |candidate| candidate.name == "ratio" }
      field.accumulate?.should be_false
    end

    it "marks the field as parameterless? alongside switch?" do
      field = CountSpec::App.schema.fields.find! { |candidate| candidate.name == "verbosity" }
      field.parameterless?.should be_true
      field.switch?.should be_false
    end
  end

  describe "bare-occurrence increment" do
    it "-v sets verbosity to 1 (from default 0)" do
      result = run(CountSpec::App, ["-v"])
      result.success?.should be_true
      result.stdout.should contain "verbosity=1"
    end

    it "-vvv compound short → 3" do
      result = run(CountSpec::App, ["-vvv"])
      result.success?.should be_true
      result.stdout.should contain "verbosity=3"
    end

    it "-v -v -v separate tokens → 3" do
      result = run(CountSpec::App, ["-v", "-v", "-v"])
      result.success?.should be_true
      result.stdout.should contain "verbosity=3"
    end

    it "--verbose --verbose long-form → 2" do
      result = run(CountSpec::App, ["--verbosity", "--verbosity"])
      result.success?.should be_true
      result.stdout.should contain "verbosity=2"
    end
  end

  describe "argv attached-value forms are rejected" do
    it "--verbosity=5 errors — count flags take no value from argv" do
      result = run(CountSpec::App, ["--verbosity=5"])
      result.exit_code.should eq 2
      result.stderr.should contain "count flag"
      result.stderr.should contain "no value"
    end

    it "-v5 errors — attached short-value form is the same shape" do
      result = run(CountSpec::App, ["-v5"])
      result.exit_code.should eq 2
      result.stderr.should contain "count flag"
    end

    it "-v100 (multi-digit attached) errors the same way" do
      result = run(CountSpec::App, ["-v100"])
      result.exit_code.should eq 2
      result.stderr.should contain "count flag"
    end

    it "-v=3 errors as a count flag without echoing the attached value" do
      result = run(CountSpec::App, ["-v=3"])
      result.exit_code.should eq 2
      result.stderr.should contain "count flag"
      result.stderr.should_not contain "attached value"
    end

    it "-vvv keeps the compound count semantic (next char alphabetic)" do
      result = run(CountSpec::App, ["-vvv"])
      result.success?.should be_true
      result.stdout.should contain "verbosity=3"
    end

    it "-v with negative attached value `-v-3` still errors" do
      result = run(CountSpec::App, ["-v-3"])
      result.exit_code.should eq 2
      result.stderr.should contain "count flag"
    end

    it "-v- (lone trailing dash) reports a stray dash, not a count-flag value" do
      result = run(CountSpec::App, ["-v-"])
      result.exit_code.should eq 2
      result.stderr.should contain "unexpected `-`"
      result.stderr.should_not contain "count flag"
    end
  end

  describe "source precedence" do
    it "env-only: VERBOSITY=3, no argv → 3" do
      result = run(CountSpec::App, [] of String, env: {"VERBOSITY" => "3"})
      result.success?.should be_true
      result.stdout.should contain "verbosity=3"
    end

    it "defaults-only: no env, no argv → 0" do
      result = run(CountSpec::App, [] of String)
      result.success?.should be_true
      result.stdout.should contain "verbosity=0"
    end

    it "argv resets env: VERBOSITY=2 + `-v -v -v` → 3 (not 5)" do
      result = run(CountSpec::App, ["-v", "-v", "-v"], env: {"VERBOSITY" => "2"})
      result.success?.should be_true
      result.stdout.should contain "verbosity=3"
    end

    it "argv resets defaults: declared default 0 + `-v` → 1" do
      result = run(CountSpec::App, ["-v"])
      result.success?.should be_true
      result.stdout.should contain "verbosity=1"
    end

    it "env-set count + bare argv increments resets to argv count" do
      result = run(CountSpec::App, ["-v", "-v", "-v"], env: {"VERBOSITY" => "2"})
      result.success?.should be_true
      result.stdout.should contain "verbosity=3"
    end
  end

  describe "block-form `accumulate true`" do
    it "behaves identically to the kwarg form" do
      result = run(CountSpec::BlockForm, ["-vv"])
      result.success?.should be_true
      result.stdout.should contain "verbosity=2"
    end
  end

  describe "UInt32 integer type" do
    it "increments through the unsigned setter" do
      result = run(CountSpec::Unsigned, ["-nnn"])
      result.success?.should be_true
      result.stdout.should contain "count=3"
    end
  end

  describe "help rendering" do
    it "appends `...` to the long form" do
      result = run(CountSpec::App, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "--verbosity..."
    end
  end

  describe "overflow handling" do
    it "wraps overflow as a friendly ParseError with the user-typed label" do
      result = run(CountSpec::TinyVerbose, ["-#{"v" * 128}"])
      result.exit_code.should eq 2
      result.stderr.should contain "-v"
      result.stderr.should contain "exceeded"
    end

    it "reports a trailing long alias when that occurrence overflows" do
      result = run(CountSpec::TinyAccum, ["-#{"v" * 127}", "--verbose"])
      result.exit_code.should eq 2
      result.stderr.should contain "--verbose"
      result.stderr.should contain "exceeded"
    end

    it "reports compound short overflow with the short label" do
      result = run(CountSpec::TinyAccum, ["-#{"v" * 128}"])
      result.exit_code.should eq 2
      result.stderr.should contain "-v"
      result.stderr.should contain "exceeded"
    end
  end

  describe "suggestions" do
    it "suggests repeated long form when no short is configured" do
      result = run(CountSpec::NoShortCount, ["--verbosity=5"])
      result.exit_code.should eq 2
      result.stderr.should contain "--verbosity --verbosity --verbosity"
      result.stderr.should_not contain "-vvv"
    end
  end

  describe "constraints use the count value" do
    it "does not fire requires when the count stays zero" do
      result = run(CountSpec::CountRequires, [] of String, env: {"VERBOSE" => "0"})
      result.exit_code.should eq 0
    end

    it "fires requires when the count is incremented" do
      result = run(CountSpec::CountRequires, ["-v"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "log"
    end

    it "does not satisfy an at_least_one group with zero from env" do
      result = run(CountSpec::CountGroup, [] of String, env: {"COUNT_GROUP_VERBOSE" => "0"})
      result.exit_code.should_not eq 0
      result.stderr.should contain "flags"
    end

    it "satisfies an at_least_one group when incremented" do
      result = run(CountSpec::CountGroup, ["--verbose"])
      result.exit_code.should eq 0
    end
  end

  describe "compound shorts with non-letter bindings" do
    it "treats a bound trailing digit as a separate short" do
      result = run(CountSpec::BoundNonLetterShort, ["-v1"])
      result.exit_code.should eq 0
      result.stdout.should contain "verbosity=1"
      result.stdout.should contain "one=true"
    end

    it "still rejects unbound trailing digits as attached count values" do
      result = run(CountSpec::BoundNonLetterShort, ["-v5"])
      result.exit_code.should_not eq 0
      result.stderr.should contain "count flag"
    end
  end
end
