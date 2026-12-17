require "../spec_helper"

macro shared_flags
  option verbose : Bool = false, short: "v"
  flag quiet, short: "q"
end

module SharedFlagsSpec
  class Child < Faceplate::Command
    shared_flags
    option port : Int32 = 8080

    def call : Int32?
      0
    end
  end

  class Parent < Faceplate::Command
    shared_flags
    subcommand Child

    def call : Int32?
      0
    end
  end

  class Grandchild < Faceplate::Command
    shared_flags
    option steps : Int32?

    def call : Int32?
      0
    end
  end

  class Mid < Faceplate::Command
    shared_flags
    subcommand Grandchild

    def call : Int32?
      0
    end
  end

  class Root < Faceplate::Command
    shared_flags
    subcommand Mid

    def call : Int32?
      0
    end
  end
end

describe "shared-flag pattern (plain Crystal macro)" do
  it "installs the option onto a direct child via the macro call" do
    field = SharedFlagsSpec::Child.schema.find_by_long("verbose")
    field.should_not be_nil
    field.not_nil!.kind.should eq Faceplate::FieldInfo::Kind::Option
  end

  it "installs the flag onto a direct child via the macro call" do
    field = SharedFlagsSpec::Child.schema.find_by_long("quiet")
    field.should_not be_nil
    field.not_nil!.kind.should eq Faceplate::FieldInfo::Kind::Option
    field.not_nil!.switch?.should be_true
  end

  it "exposes the installed field as a normal getter" do
    child = SharedFlagsSpec::Child.new
    child.verbose.should be_false
    child.quiet?.should be_false
  end

  it "preserves declared short keys" do
    SharedFlagsSpec::Child.schema.find_by_short('v').try(&.name).should eq "verbose"
    SharedFlagsSpec::Child.schema.find_by_short('q').try(&.name).should eq "quiet"
  end

  it "lets the parser populate inherited fields end-to-end" do
    instance = SharedFlagsSpec::Child.parse(["--verbose", "--port", "9000"])

    instance.verbose.should be_true
    instance.port.should eq 9000
  end

  it "works at depth 2+ trivially (no framework cascade needed)" do
    field = SharedFlagsSpec::Grandchild.schema.find_by_long("verbose")
    field.should_not be_nil
    SharedFlagsSpec::Grandchild.new.verbose.should be_false
  end

  it "keeps each command independent — opting out is the absence of a macro call" do
    SharedFlagsSpec::Parent.schema.find_by_long("verbose").should_not be_nil
    SharedFlagsSpec::Mid.schema.find_by_long("verbose").should_not be_nil
  end
end

module MixinFlagsSpec
  module NetFlags
    macro included
      option host : String = "localhost", description: "Target host"
      flag insecure, description: "Skip TLS verification"
    end
  end

  class Server < Faceplate::Command
    include NetFlags
    option port : Int32 = 8080

    def call : Int32?
      stdout.puts "host=#{host} insecure=#{insecure?} port=#{port}"
      0
    end
  end
end

describe "module-mixin shared flags (`include` + `macro included`)" do
  it "installs the mixed-in options onto the including command" do
    MixinFlagsSpec::Server.schema.find_by_long("host").should_not be_nil
    MixinFlagsSpec::Server.schema.find_by_long("insecure").should_not be_nil
  end

  it "reads the mixed-in fields through native getters" do
    inst = MixinFlagsSpec::Server.new
    inst.host.should eq "localhost"
    inst.insecure?.should be_false
  end

  it "parses the mixed-in flags from argv end-to-end" do
    r = Faceplate::TestRunner.run(MixinFlagsSpec::Server, ["--host", "example.com", "--insecure"])
    r.success?.should be_true
    r.stdout.should contain "host=example.com insecure=true"
  end

  it "surfaces the mixed-in options in help" do
    help = MixinFlagsSpec::Server.format_help
    help.should contain "--host"
    help.should contain "--insecure"
  end
end

module SectionSharingSpec
  module ModuleSection
    macro included
      option_section "Network" do
        option host : String = "localhost", description: "Target host"
      end
    end
  end

  abstract class SectionBase < Faceplate::Command
    option_section "Global" do
      option verbose : Bool = false, short: "v", description: "Verbose"
    end
  end

  class App < SectionBase
    include ModuleSection

    option_section "Local" do
      option retries : Int32 = 3, description: "Retry count"
    end

    option port : Int32 = 8080, description: "Port to bind"

    def call : Int32?
      0
    end
  end
end

describe "`option_section` grouping across all three sharing paths" do
  it "tags each option with its section regardless of provenance" do
    schema = SectionSharingSpec::App.schema
    schema.find_by_long("verbose").not_nil!.section.should eq "Global"
    schema.find_by_long("host").not_nil!.section.should eq "Network"
    schema.find_by_long("retries").not_nil!.section.should eq "Local"
    schema.find_by_long("port").not_nil!.section.should be_nil
  end

  it "pins the default section first, then one heading per named section in first-appearance order" do
    help = SectionSharingSpec::App.format_help
    oi = help.index("Options:").not_nil!
    gi = help.index("Global:").not_nil!
    ni = help.index("Network:").not_nil!
    li = help.index("Local:").not_nil!
    (oi < gi).should be_true
    (gi < ni).should be_true
    (ni < li).should be_true
  end

  it "places each option under its own section heading" do
    help = SectionSharingSpec::App.format_help
    oi = help.index("Options:").not_nil!
    gi = help.index("Global:").not_nil!
    ni = help.index("Network:").not_nil!
    li = help.index("Local:").not_nil!
    (help.index("--port").not_nil! > oi).should be_true
    (help.index("--port").not_nil! < gi).should be_true
    (help.index("--help").not_nil! > oi).should be_true
    (help.index("--help").not_nil! < gi).should be_true
    (help.index("--verbose").not_nil! > gi).should be_true
    (help.index("--verbose").not_nil! < ni).should be_true
    (help.index("--host").not_nil! > ni).should be_true
    (help.index("--host").not_nil! < li).should be_true
    (help.index("--retries").not_nil! > li).should be_true
  end
end

module SubcommandNameOverrideSpec
  class Child < Faceplate::Command
    name "renamed"
    aliases "r", "shorty"
  end

  class Parent < Faceplate::Command
    subcommand Child
  end

  class LateChild < Faceplate::Command
    def call : Int32?
      stdout.puts "child"
      0
    end
  end

  class LateParent < Faceplate::Command
    subcommand LateChild
  end

  class LateChild
    name "renamed-late"
    aliases "late-r"
  end
end

describe "subcommand registration honors in-class name/aliases" do
  it "uses the in-class `name` as canonical when no registration-site `as:` is given" do
    SubcommandNameOverrideSpec::Parent.resolve_subcommand("renamed").should eq SubcommandNameOverrideSpec::Child
  end

  it "exposes the in-class name in the parent's schema" do
    sub = SubcommandNameOverrideSpec::Parent.schema.subcommands.first
    sub.canonical.should eq "renamed"
  end

  it "unions in-class aliases with the registration-site ones" do
    SubcommandNameOverrideSpec::Parent.resolve_subcommand("r").should eq SubcommandNameOverrideSpec::Child
    SubcommandNameOverrideSpec::Parent.resolve_subcommand("shorty").should eq SubcommandNameOverrideSpec::Child
  end

  it "dispatches through a name declared after registration" do
    result = Faceplate::TestRunner.run(SubcommandNameOverrideSpec::LateParent, ["renamed-late"])
    result.exit_code.should eq 0
    result.stdout.should contain "child"
  end

  it "dispatches through an alias declared after registration" do
    result = Faceplate::TestRunner.run(SubcommandNameOverrideSpec::LateParent, ["late-r"])
    result.exit_code.should eq 0
    result.stdout.should contain "child"
  end

  it "reflects late canonical names in the parent schema" do
    SubcommandNameOverrideSpec::LateParent.schema.subcommands.first.canonical.should eq "renamed-late"
  end
end
