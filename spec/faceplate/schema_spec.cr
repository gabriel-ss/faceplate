require "../spec_helper"

private class SchemaProbe < Faceplate::Command
  description "A probe for the schema emission layer"
  version "9.9.9"
  aliases "p"
  disable_builtins

  option port : Int32 = 8080,
    short: "pP", env: "PORT", description: "Port to bind to"

  option host : String = "0.0.0.0" do
    short "h"
    aliases ["bind-addr", "listen-addr"]
  end

  option label : String?, env: "LABEL"

  argument config : Path, description: "Config file"

  flag dry_run, short: "n", description: "Plan without executing"

  def call : Int32?
    0
  end
end

private class BlankVersionProbe < Faceplate::Command
  disable_builtins

  def self.faceplate_version : String?
    ""
  end

  def call : Int32?
    0
  end
end

module SchemaBehaviorSpec
  class CacheProbe < Faceplate::Command
    example "cache-probe --name ok"
    option name : String? = nil

    def call : Int32?
      0
    end
  end

  class NestedSchemaProbe < Faceplate::Command
    option foo : String?, aliases: %w[f1 f2]

    def call : Int32?
      0
    end
  end

  class NestedGroupProbe < Faceplate::Command
    group :pair, require: :together do
      option a : String?
      option b : String?
    end

    def call : Int32?
      0
    end
  end

  enum ArgMode
    Fast
    Safe
    Thorough
  end

  class EnumArg < Faceplate::Command
    argument mode : ArgMode, description: "Run mode"

    def call : Int32?
      0
    end
  end

  class RepeatEnumOpt < Faceplate::Command
    option modes : Array(ArgMode) = [] of ArgMode

    def call : Int32?
      0
    end
  end

  class HashEnumOpt < Faceplate::Command
    option modes : Hash(String, ArgMode) = {} of String => ArgMode
    option headers : Hash(String, String) = {} of String => String

    def call : Int32?
      0
    end
  end

  class HashEnumKeyOpt < Faceplate::Command
    option modes : Hash(ArgMode, String) = {} of ArgMode => String

    def call : Int32?
      0
    end
  end

  class LongPlaceholderOpt < Faceplate::Command
    option output : String?, long: "out"
    option out_file : String?

    def call : Int32?
      0
    end
  end

  class DefaultsProbe < Faceplate::Command
    DEFAULT_MODE = ArgMode::Fast
    option jobs : Int32 = 4
    option name : String = "world"
    option mode : ArgMode = ArgMode::Thorough
    option mode_const : ArgMode = DEFAULT_MODE
    option required_opt : String
    option maybe : String?
    option tags : Array(String) = [] of String
    flag verbose, short: "v"
    argument strict : Bool = false

    def call : Int32?
      0
    end
  end

  class HiddenNilProbe < Faceplate::Command
    option foo : String? do
      hidden nil
    end

    def call : Int32?
      0
    end
  end

  class CollisionChildA < Faceplate::Command
    def call : Int32?
      stdout.puts "a"
      0
    end
  end

  class CollisionChildB < Faceplate::Command
    def call : Int32?
      stdout.puts "b"
      0
    end
  end

  class CollisionParent < Faceplate::Command
    subcommand CollisionChildA
    subcommand CollisionChildB
  end

  class CollisionChildB
    name "collision-child-a"
  end
end

describe Faceplate::Schema do
  describe "command-level metadata" do
    it "carries the canonical name, description, version, aliases" do
      schema = SchemaProbe.schema
      schema.command_name.should eq "schema-probe"
      schema.description.should eq "A probe for the schema emission layer"
      schema.version.should eq "9.9.9"
      schema.aliases.should eq ["p"]
    end

    it "treats a blank runtime version as absent (nil)" do
      BlankVersionProbe.schema.version.should be_nil
    end
  end

  describe "field enumeration" do
    it "includes every declared field in declaration order" do
      names = SchemaProbe.schema.fields.map(&.name)
      names.should eq %w[port host label config dry_run]
    end

    it "separates arguments from options/flags" do
      schema = SchemaProbe.schema
      schema.arguments.map(&.name).should eq %w[config]
      schema.options.map(&.name).should eq %w[port host label dry_run]
    end
  end

  describe "field properties" do
    it "carries kwargs-form properties" do
      port = SchemaProbe.schema.find_by_long("port").not_nil!
      port.kind.should eq Faceplate::FieldInfo::Kind::Option
      port.short.should eq "pP"
      port.env.should eq "PORT"
      port.description.should eq "Port to bind to"
      port.has_default?.should be_true
    end

    it "carries block-form properties that override kwargs" do
      host = SchemaProbe.schema.find_by_long("host").not_nil!
      host.short.should eq "h"
      host.aliases.should eq ["bind-addr", "listen-addr"]
    end

    it "defaults long to the kebab-cased ivar name" do
      dr = SchemaProbe.schema.find_by_long("dry-run").not_nil!
      dr.name.should eq "dry_run"
      dr.long.should eq "dry-run"
      dr.kind.should eq Faceplate::FieldInfo::Kind::Option
      dr.switch?.should be_true
    end

    it "marks fields without defaults as has_default == false" do
      label = SchemaProbe.schema.find_by_long("label").not_nil!
      label.has_default?.should be_false
    end

    it "defaults hidden to false" do
      port = SchemaProbe.schema.find_by_long("port").not_nil!
      port.hidden?.should be_false
    end

    it "tags arguments correctly" do
      config = SchemaProbe.schema.arguments.first
      config.name.should eq "config"
      config.kind.should eq Faceplate::FieldInfo::Kind::Argument
      config.description.should eq "Config file"
    end

    it "advertises a repeatable value option with a `...` suffix" do
      modes = SchemaBehaviorSpec::RepeatEnumOpt.schema.find_by_long("modes").not_nil!
      modes.multi?.should be_true
      modes.value_suffix { |value| value }.should end_with "..."
      SchemaProbe.schema.find_by_long("label").not_nil!.value_suffix { |value| value }.should_not contain "..."
    end

    it "renders a KEY= value placeholder for Hash options, not a bare value" do
      s = SchemaBehaviorSpec::HashEnumOpt.schema
      s.find_by_long("modes").not_nil!.hash?.should be_true
      enum_suffix = s.find_by_long("modes").not_nil!.value_suffix { |v| v }
      enum_suffix.should start_with "=KEY="
      enum_suffix.should contain "fast"
      enum_suffix.should end_with "..."
      s.find_by_long("headers").not_nil!.value_suffix { |v| v }.should eq "=KEY=VAL..."
    end

    it "derives the value placeholder from `long:`, not the ivar name" do
      s = SchemaBehaviorSpec::LongPlaceholderOpt.schema
      s.find_by_long("out").not_nil!.value_suffix { |v| v }.should eq "=OUT"
      s.find_by_long("out-file").not_nil!.value_suffix { |v| v }.should eq "=OUT_FILE"
    end
  end

  describe "lookup helpers" do
    it "finds options by long name" do
      SchemaProbe.schema.find_by_long("port").try(&.name).should eq "port"
    end

    it "finds options by alias" do
      SchemaProbe.schema.find_by_long("listen-addr").try(&.name).should eq "host"
    end

    it "finds options by short character" do
      SchemaProbe.schema.find_by_short('P').try(&.name).should eq "port"
      SchemaProbe.schema.find_by_short('h').try(&.name).should eq "host"
      SchemaProbe.schema.find_by_short('n').try(&.name).should eq "dry_run"
    end

    it "returns nil on unknown lookups" do
      SchemaProbe.schema.find_by_long("nope").should be_nil
      SchemaProbe.schema.find_by_short('z').should be_nil
    end

    it "finds any field (option or argument) by canonical name" do
      SchemaProbe.schema.find_by_name("port").try(&.kind).should eq Faceplate::FieldInfo::Kind::Option
      SchemaProbe.schema.find_by_name("config").try(&.kind).should eq Faceplate::FieldInfo::Kind::Argument
      SchemaProbe.schema.find_by_name("dry_run").try(&.name).should eq "dry_run"
      SchemaProbe.schema.find_by_name("missing").should be_nil
    end
  end

  describe "defensive copies" do
    it "returns fresh top-level arrays" do
      schema = SchemaBehaviorSpec::CacheProbe.schema
      schema.fields.clear
      schema.subcommands.clear
      schema.groups.clear

      SchemaBehaviorSpec::CacheProbe.schema.fields.should_not be_empty
      result = Faceplate::TestRunner.run(SchemaBehaviorSpec::CacheProbe, ["--name", "ok"])
      result.success?.should be_true
    end

    it "keeps cached examples when a caller clears the returned array" do
      SchemaBehaviorSpec::CacheProbe.schema.examples.clear
      SchemaBehaviorSpec::CacheProbe.schema.examples.map(&.command).should eq ["cache-probe --name ok"]
    end

    it "returns fresh FieldInfo aliases arrays" do
      field = SchemaBehaviorSpec::NestedSchemaProbe.schema.find_by_name("foo").not_nil!
      aliases = field.aliases
      aliases.clear
      SchemaBehaviorSpec::NestedSchemaProbe.schema.find_by_name("foo").not_nil!.aliases.should_not be_empty
    end

    it "returns fresh GroupInfo members arrays" do
      group = SchemaBehaviorSpec::NestedGroupProbe.schema.groups.first
      members = group.members
      members.clear
      SchemaBehaviorSpec::NestedGroupProbe.schema.groups.first.members.should_not be_empty
    end
  end

  describe "enum choices" do
    it "exposes choices for enum positionals" do
      field = SchemaBehaviorSpec::EnumArg.schema.arguments.first
      field.choices.should_not be_nil
      field.choices.not_nil!.should contain "fast"
      field.choices.not_nil!.should contain "thorough"
    end

    it "lists accepted choices for invalid enum positional values" do
      result = Faceplate::TestRunner.run(SchemaBehaviorSpec::EnumArg, ["weird"])
      result.exit_code.should eq 2
      result.stderr.should contain "expected one of"
      result.stderr.should contain "fast"
    end

    it "exposes choices for a repeat-form Array(Enum) option (from the element enum)" do
      field = SchemaBehaviorSpec::RepeatEnumOpt.schema.find_by_long("modes").not_nil!
      field.choices.should_not be_nil
      field.choices.not_nil!.should contain "fast"
      field.choices.not_nil!.should contain "thorough"
    end

    it "exposes choices for a Hash(String, Enum) option (from the value enum)" do
      field = SchemaBehaviorSpec::HashEnumOpt.schema.find_by_long("modes").not_nil!
      field.choices.should_not be_nil
      field.choices.not_nil!.should contain "fast"
      field.choices.not_nil!.should contain "thorough"
    end

    it "lists accepted choices for an invalid enum KEY in a Hash option" do
      result = Faceplate::TestRunner.run(SchemaBehaviorSpec::HashEnumKeyOpt, ["--modes", "bogus=x"])
      result.exit_code.should eq 2
      result.stderr.should contain "invalid key"
      result.stderr.should contain "bogus"
      result.stderr.should contain "expected one of"
      result.stderr.should contain "fast"
    end
  end

  describe "default descriptions" do
    it "captures a clean display string for simple-literal and enum defaults" do
      s = SchemaBehaviorSpec::DefaultsProbe.schema
      s.find_by_long("jobs").not_nil!.default_desc.should eq "4"
      s.find_by_long("name").not_nil!.default_desc.should eq "world"
      s.find_by_long("mode").not_nil!.default_desc.should eq "thorough"
    end

    it "captures a Bool argument's default (BoolLiteral is a captured kind)" do
      s = SchemaBehaviorSpec::DefaultsProbe.schema
      s.find_by_name("strict").not_nil!.default_desc.should eq "false"
    end

    it "coerces a block-form `hidden nil` to not-hidden" do
      SchemaBehaviorSpec::HiddenNilProbe.schema.find_by_name("foo").not_nil!.hidden?.should be_false
    end

    it "leaves default_desc nil where there's nothing useful to show" do
      s = SchemaBehaviorSpec::DefaultsProbe.schema
      s.find_by_long("required-opt").not_nil!.default_desc.should be_nil
      s.find_by_long("maybe").not_nil!.default_desc.should be_nil
      s.find_by_long("tags").not_nil!.default_desc.should be_nil
      s.find_by_long("verbose").not_nil!.default_desc.should be_nil
      s.find_by_long("mode-const").not_nil!.default_desc.should be_nil
    end
  end

  describe "subcommand validation" do
    it "detects a canonical collision created by late rename" do
      expect_raises(Faceplate::InternalError, /subcommand name collision/) do
        SchemaBehaviorSpec::CollisionParent.schema
      end
    end
  end

  describe "hand-built schema data" do
    it "preserves command metadata" do
      schema = Faceplate::Schema.new(
        command_name: "x",
        description: "Foo & Bar",
        fields: [
          Faceplate::FieldInfo.new(
            kind: :argument, name: "thing", type_name: "String",
            has_default: false, required: true,
            description: "<a & b>",
          ),
        ] of Faceplate::FieldInfo,
      )
      schema.command_name.should eq "x"
    end
  end
end
