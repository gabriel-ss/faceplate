require "../../spec_helper"

module GeneratorFixtures
  class Run < Faceplate::Command
    description "Run the thing"
    version "1.2.3"
    builtin_man
    builtin_docs
    option port : Int32 = 8080, short: "p", description: "Port"
    flag verbose
    argument input : String, description: "Input file"

    def call : Int32?
      0
    end
  end

  enum ArgMode
    Quick
    Thorough
  end

  class EnumArg < Faceplate::Command
    argument mode : ArgMode, description: "Run mode"

    def call : Int32?
      0
    end
  end

  class MdChild < Faceplate::Command
    description "Child command"
    option opt : String?

    def call : Int32?
      0
    end
  end

  class MdParent < Faceplate::Command
    description "Parent"
    option root_opt : String?
    subcommand MdChild, as: "child"

    def call : Int32?
      0
    end
  end

  class SharedLeaf < Faceplate::Command
    description "Shared leaf"

    def call : Int32?
      0
    end
  end

  class SharedRoot < Faceplate::Command
    subcommand SharedLeaf, as: "a"
    subcommand SharedLeaf, as: "b"
  end

  class RootSectionApp < Faceplate::Command
    option mode : String?

    def call : Int32?
      0
    end
  end

  class AnchorNested < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class AnchorDirect < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class AnchorFoo < Faceplate::Command
    subcommand AnchorNested, as: "bar"
  end

  class AnchorRoot < Faceplate::Command
    subcommand AnchorFoo, as: "foo"
    subcommand AnchorDirect, as: "foo-bar"

    def call : Int32?
      0
    end
  end

  class ArtifactChild < Faceplate::Command
    description "child does things"
    builtin_docs
    builtin_man

    def call : Int32?
      0
    end
  end

  class ArtifactRoot < Faceplate::Command
    description "root does other things"
    subcommand ArtifactChild, as: "child"

    def call : Int32?
      0
    end
  end

  class NestedLeaf < Faceplate::Command
    description "a leaf"

    def call : Int32?
      0
    end
  end

  class NestedMid < Faceplate::Command
    description "an intermediate router"
    subcommand NestedLeaf, as: "leaf"
  end

  class NestedRoot < Faceplate::Command
    subcommand NestedMid, as: "mid"

    def call : Int32?
      0
    end
  end

  abstract class DocsBuiltinBase < Faceplate::Command
    builtin_docs flag: "--generate-docs"
  end

  class DocsBuiltinSub < DocsBuiltinBase
    description "the leaf"

    def call : Int32?
      0
    end
  end

  class DocsBuiltinRoot < DocsBuiltinBase
    subcommand DocsBuiltinSub, as: "sub"

    def call : Int32?
      0
    end
  end

  class DocsSubcommandApp < Faceplate::Command
    description "my actual app description"
    builtin_docs flag: false, subcommand: "docs"

    def call : Int32?
      0
    end
  end

  class DocsMarkerEdge < Faceplate::Command
    option pipe : String = "a\\|b"
    option blank : String = ""
    option slash : String = "a\\b"

    def call : Int32?
      0
    end
  end

  class DashDefaultMan < Faceplate::Command
    builtin_man
    option region : String = "us-east-1", description: "Region"

    def call : Int32?
      0
    end
  end

  class CommandsAlpha < Faceplate::Command
    description "Do alpha"

    def call : Int32?
      0
    end
  end

  class CommandsBeta < Faceplate::Command
    description "Do beta"

    def call : Int32?
      0
    end
  end

  class CommandsRoot < Faceplate::Command
    builtin_docs flag: "--generate-docs"
    subcommand CommandsAlpha, as: "alpha"
    subcommand CommandsBeta, as: "beta"

    def call : Int32?
      0
    end
  end

  abstract class ManBase < Faceplate::Command
    builtin_man flag: "--generate-man"
  end

  class ManLeaf < ManBase
    description "the leaf command"

    def call : Int32?
      0
    end
  end

  class ManMid < ManBase
    subcommand ManLeaf, as: "leaf"
  end

  class ManRoot < ManBase
    subcommand ManMid, as: "mid"

    def call : Int32?
      0
    end
  end

  class ManThSub < Faceplate::Command
    description "the leaf"

    def call : Int32?
      0
    end
  end

  class ManThRoot < Faceplate::Command
    subcommand ManThSub, as: "sub"

    def call : Int32?
      0
    end
  end

  class KebabLeaf < Faceplate::Command
    description "kebab leaf"

    def call : Int32?
      0
    end
  end

  class KebabRoot < Faceplate::Command
    description "kebab root"
    builtin_man
    option out_dir : String?, long: "out-dir", description: "Output directory"
    argument in_file : String, value_name: "IN-FILE", description: "Input"

    def call : Int32?
      0
    end
  end

  class KebabRouter < Faceplate::Command
    description "kebab router"
    subcommand KebabLeaf, as: "do-thing"

    def call : Int32?
      0
    end
  end

  class PreReleaseVersion < Faceplate::Command
    version "1.0.0-beta.1"
    builtin_man

    def call : Int32?
      0
    end
  end

  class QuotedVersion < Faceplate::Command
    description "quoted version"

    def self.faceplate_version : String?
      %(1.0"evil)
    end

    def call : Int32?
      0
    end
  end

  class QuotedLabel < Faceplate::Command
    option_section "say \"hi\"" do
      option verbose : Bool = false, short: "v", description: "loud"
    end

    def call : Int32?
      0
    end
  end

  class DocsGroupA < Faceplate::Command
    description "the a command"

    def call : Int32?
      0
    end
  end

  class DocsGroupB < Faceplate::Command
    description "the b command"

    def call : Int32?
      0
    end
  end

  class DocsGroupOrderRoot < Faceplate::Command
    builtin_docs flag: "--generate-docs"
    subcommand DocsGroupB, as: "bcmd", group: "Extra"
    subcommand DocsGroupA, as: "acmd"

    def call : Int32?
      0
    end
  end

  class DocsIndentedDesc < Faceplate::Command
    builtin_docs flag: "--generate-docs"
    description "intro line\n\n    indented tail"

    def call : Int32?
      0
    end
  end

  class BackslashLabel < Faceplate::Command
    option_section "back\\slash" do
      option verbose : Bool = false, short: "v", description: "loud"
    end

    def call : Int32?
      0
    end
  end

  class DigitDocs < Faceplate::Command
    description "1.5x faster than v2"
    version "1.0.0"

    def call : Int32?
      0
    end
  end

  class ListDocs < Faceplate::Command
    description "steps:\n1. first\n2. second"

    def call : Int32?
      0
    end
  end

  class RepeatOpts < Faceplate::Command
    option tags : Array(String) = %w[], description: "Tags"
    option headers : Hash(String, String) = {} of String => String, description: "Headers"

    def call : Int32?
      0
    end
  end

  class MultiLineDesc < Faceplate::Command
    description "First line summary\nSecond paragraph with detail."

    def call : Int32?
      0
    end
  end

  class BacktickExample < Faceplate::Command
    example "VERSION=`git rev-parse HEAD` deploy"

    def call : Int32?
      0
    end
  end

  class ActionCellDocs < Faceplate::Command
    action :zap, flag: "--zap", description: "zap a | b" { }
    option target : String = "", description: "pipe c | d"

    def call : Int32?
      0
    end
  end
end
