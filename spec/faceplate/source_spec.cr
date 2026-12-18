require "../spec_helper"

module SourceSpec
  abstract class Base < Faceplate::Command
    option port : Int32 = 8080, env: "PORT", short: "p"
    option color : Bool = true, env: "COLOR", negation: "no-color"
  end

  class Options < Base
    option token : String?, env: "TOKEN"
    option out_file : String?, long: "output", aliases: %w[dest]
    option verbosity : Int32 = 0, short: "v", accumulate: true, env: "VERBOSE"
    option tags : Array(String), env: "TAGS", env_split: ","
    option headers : Hash(String, String), env: "HEADERS", env_split: ","
    argument inputs : Array(String)
  end

  class Check < Base
    group :selection, require: :at_most_one do
      option enabled : Bool = true, negation: "disabled"
      flag other
    end
    argument file : Path

    before { stdout.puts source_of(:port) }

    def call : Int32?
      stdout.puts "#{source_of(:file)} #{provided?(:enabled)} #{enabled?}"
      0
    end
  end

  class Root < Faceplate::Command
    subcommand Check
  end

  class Audit < Faceplate::Command
    flag provided
    option source_of : String?, env: "FROM"
    option retries : Int32 = 0 do
      validate { |count| !provided?(:retries) || count > 0 || "must be positive when supplied" }
    end
  end
end

describe "command field sources" do
  it "distinguishes identical values from defaults, env and argv" do
    defaults = SourceSpec::Options.parse([] of String, env: {} of String => String)
    env = SourceSpec::Options.parse([] of String, env: {"PORT" => "8080"})
    argv = SourceSpec::Options.parse(%w[-p8080], env: {"PORT" => "invalid"})
    [defaults.port, env.port, argv.port].should eq [8080, 8080, 8080]
    defaults.source_of(:port).should eq Faceplate::Source::Default
    defaults.provided?(:port).should be_false
    env.source_of(:port).should eq Faceplate::Source::Env
    env.provided?(:port).should be_true
    argv.source_of(:port).should eq Faceplate::Source::Argv
    argv.provided?(:port).should be_true
  end

  it "counts explicitly supplied false, zero and empty strings as provided" do
    env = {"VERBOSE" => "0", "TOKEN" => "", "COLOR" => "false"}
    opts = SourceSpec::Options.parse([] of String, env)
    opts.color?.should be_false
    opts.provided?(:color).should be_true
    opts.source_of(:color).env?.should be_true
    opts.verbosity.should eq 0
    opts.provided?(:verbosity).should be_true
    opts.token.should eq ""
    opts.provided?(:token).should be_true
    negated = SourceSpec::Options.parse(%w[--no-color], env)
    negated.color?.should be_false
    negated.source_of(:color).argv?.should be_true
    negated.provided?(:color).should be_true
  end

  it "reports defaults for omitted nilables, flags and empty collections" do
    opts = SourceSpec::Options.parse([] of String, {"TAGS" => ""})
    opts.source_of(:token).default?.should be_true
    opts.provided?(:color).should be_false
    opts.provided?(:tags).should be_false
    opts.provided?(:inputs).should be_false
    opts.provided?(:headers).should be_false
    opts.provided?(:verbosity).should be_false
  end

  it "uses the declared field name and tracks the winning source of the whole collection" do
    env = {"TAGS" => "a,b", "HEADERS" => "x=1,y=2", "VERBOSE" => "5"}
    opts = SourceSpec::Options.parse(%w[--dest=log -vv --tags c --tags d one two], env)
    opts.source_of(:out_file).argv?.should be_true
    opts.source_of(:inputs).argv?.should be_true
    opts.source_of(:verbosity).argv?.should be_true
    opts.source_of(:tags).argv?.should be_true
    opts.tags.should eq %w[c d]
    opts.source_of(:headers).env?.should be_true
    opts.headers.should eq({"x" => "1", "y" => "2"})
  end

  it "supports runtime field names from a resolved leaf and rejects unknown names" do
    leaf = SourceSpec::Root.parse(%w[check --disabled file], env: {} of String => String)
    fields = leaf.class.schema.fields.select { |field| leaf.provided?(field.name) }
    fields.map(&.name).sort!.should eq %w[enabled file]
    leaf.source_of("file").argv?.should be_true
    expect_raises(ArgumentError, /unknown field.*prot/) { leaf.source_of("prot") }
    expect_raises(ArgumentError, /unknown field.*help/) { leaf.provided?("help") }
  end

  it "supports source checks during validation and does not reserve the new method names" do
    opts = SourceSpec::Audit.parse(%w[--provided], {"FROM" => "env"})
    opts.provided?.should be_true
    opts.source_of.should eq "env"
    opts.provided?(:provided).should be_true
    opts.source_of(:source_of).env?.should be_true
    expect_raises(Faceplate::ParseError, /positive when supplied/) { SourceSpec::Audit.parse(%w[--retries=0]) }
  end

  it "allows inspection in hooks and call without changing group semantics" do
    result = Faceplate::TestRunner.run(SourceSpec::Root, %w[check --disabled --other file], env: {"PORT" => "80"})
    result.stderr.should be_empty
    result.exit_code.should eq 0
    result.stdout.should eq "Env\nArgv true false\n"
  end
end
