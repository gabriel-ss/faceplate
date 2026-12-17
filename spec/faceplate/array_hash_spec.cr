require "../spec_helper"

module ArrayHashSpec
  class Repeated < Faceplate::Command
    option tags : Array(String), short: "t"
    option ports : Array(Int32) = [8080, 8081]

    def call : Int32?
      0
    end
  end

  class EnvVsArgv < Faceplate::Command
    option tags : Array(String), env: "TAGS"

    def call : Int32?
      stdout.puts "tags=#{tags.inspect}"
      0
    end
  end

  class WithVariadic < Faceplate::Command
    option verbose : Bool = false
    argument name : String
    argument files : Array(Path)

    def call : Int32?
      0
    end
  end

  class OnlyVariadic < Faceplate::Command
    argument paths : Array(String)

    def call : Int32?
      0
    end
  end

  class IntVariadic < Faceplate::Command
    argument nums : Array(Int32)

    def call : Int32?
      0
    end
  end

  class VariadicValidateArg < Faceplate::Command
    argument tags : Array(String) do
      validate { |v| !v.includes?("bad") || "invalid tag" }
    end

    def call : Int32?
      0
    end
  end

  class HashOpt < Faceplate::Command
    option headers : Hash(String, String), short: "H"
    option mappings : Hash(String, Int32) = {"a" => 1}

    def call : Int32?
      0
    end
  end

  class HashLongLabel < Faceplate::Command
    option h : Hash(String, String) = {} of String => String, long: "header"

    def call : Int32?
      0
    end
  end

  class HashBool < Faceplate::Command
    option flags : Hash(String, Bool) = {} of String => Bool, long: "header"

    def call : Int32?
      0
    end
  end

  class CapturedArray
    class_property nums : Array(Int32) = [] of Int32
  end

  class ArrayDefaultOnEnvError < Faceplate::Command
    option nums : Array(Int32) = [7], env: "ARRAY_NUMS"
    on_error { |_e| CapturedArray.nums = nums }

    def call : Int32?
      0
    end
  end

  class EnvSplitArray < Faceplate::Command
    option tags : Array(String) = [] of String, env: "SPLIT_TAGS", env_split: ","

    def call : Int32?
      stdout.puts "tags=#{tags.inspect}"
      0
    end
  end

  class EnvSplitInts < Faceplate::Command
    option nums : Array(Int32) = [] of Int32, env: "SPLIT_NUMS", env_split: ","

    def call : Int32?
      stdout.puts "nums=#{nums.inspect}"
      0
    end
  end

  class EnvSplitHash < Faceplate::Command
    option labels : Hash(String, String) = {} of String => String, env: "SPLIT_LABELS", env_split: ","

    def call : Int32?
      stdout.puts "labels=#{labels.inspect}"
      0
    end
  end

  class EnvSplitMultiChar < Faceplate::Command
    option tags : Array(String) = [] of String, env: "SPLIT_MC", env_split: "::"

    def call : Int32?
      stdout.puts "tags=#{tags.inspect}"
      0
    end
  end
end

private def populate(klass, argv : Array(String)) : Faceplate::Command
  klass.parse(argv, env: {} of String => String)
end

describe "Array(T) option (repeat-form)" do
  it "accumulates across repeated occurrences" do
    cmd = populate(ArrayHashSpec::Repeated, ["--tags", "alpha", "--tags", "beta"]).as(ArrayHashSpec::Repeated)
    cmd.tags.should eq ["alpha", "beta"]
  end

  it "parses element types per token" do
    cmd = populate(ArrayHashSpec::Repeated, ["--ports", "9000", "--ports", "9001"]).as(ArrayHashSpec::Repeated)
    cmd.ports.should eq [9000, 9001]
  end

  it "replaces (does not append to) the declared default on first occurrence" do
    cmd = populate(ArrayHashSpec::Repeated, ["--ports", "1234"]).as(ArrayHashSpec::Repeated)
    cmd.ports.should eq [1234]
  end

  it "leaves declared default in place when no occurrences" do
    cmd = populate(ArrayHashSpec::Repeated, [] of String).as(ArrayHashSpec::Repeated)
    cmd.ports.should eq [8080, 8081]
  end

  it "defaults to an empty array when no default is declared" do
    cmd = populate(ArrayHashSpec::Repeated, [] of String).as(ArrayHashSpec::Repeated)
    cmd.tags.should eq [] of String
  end

  it "works through the short form too" do
    cmd = populate(ArrayHashSpec::Repeated, ["-t", "x", "-t", "y"]).as(ArrayHashSpec::Repeated)
    cmd.tags.should eq ["x", "y"]
  end
end

describe "Array(T) variadic argument" do
  it "captures all trailing positionals after the scalar arguments" do
    cmd = populate(ArrayHashSpec::WithVariadic, ["build", "a.cr", "b.cr", "c.cr"]).as(ArrayHashSpec::WithVariadic)
    cmd.name.should eq "build"
    cmd.files.should eq [Path.new("a.cr"), Path.new("b.cr"), Path.new("c.cr")]
  end

  it "is an empty array when no trailing positionals were given" do
    cmd = populate(ArrayHashSpec::WithVariadic, ["task"]).as(ArrayHashSpec::WithVariadic)
    cmd.name.should eq "task"
    cmd.files.should eq [] of Path
  end

  it "captures tokens after `--` including flag-looking ones" do
    cmd = populate(ArrayHashSpec::WithVariadic, ["task", "a.cr", "--", "--not-a-flag", "x.cr"]).as(ArrayHashSpec::WithVariadic)
    cmd.files.should eq [Path.new("a.cr"), Path.new("--not-a-flag"), Path.new("x.cr")]
  end

  it "accepts a sole variadic positional" do
    cmd = populate(ArrayHashSpec::OnlyVariadic, ["x", "y", "z"]).as(ArrayHashSpec::OnlyVariadic)
    cmd.paths.should eq ["x", "y", "z"]
  end

  it "names the variadic with `...` in an invalid-value message" do
    result = Faceplate::TestRunner.run(ArrayHashSpec::IntVariadic, ["1", "abc"])
    result.exit_code.should eq 2
    result.stderr.should contain "<NUMS...>"
  end

  it "labels a failing `validate` block with the variadic `<NAME...>` shape" do
    result = Faceplate::TestRunner.run(ArrayHashSpec::VariadicValidateArg, ["bad"])
    result.exit_code.should eq 2
    result.stderr.should contain "<TAGS...>"
  end
end

describe "Hash(K, V) option" do
  it "accumulates key=value pairs" do
    cmd = populate(ArrayHashSpec::HashOpt, ["--headers", "Content-Type=json", "--headers", "Accept=plain"]).as(ArrayHashSpec::HashOpt)
    cmd.headers.should eq({"Content-Type" => "json", "Accept" => "plain"})
  end

  it "parses typed values" do
    cmd = populate(ArrayHashSpec::HashOpt, ["--mappings", "x=42", "--mappings", "y=7"]).as(ArrayHashSpec::HashOpt)
    cmd.mappings.should eq({"x" => 42, "y" => 7})
  end

  it "replaces the declared default on first occurrence" do
    cmd = populate(ArrayHashSpec::HashOpt, ["--mappings", "z=99"]).as(ArrayHashSpec::HashOpt)
    cmd.mappings.should eq({"z" => 99})
  end

  it "leaves the declared default in place when no occurrences" do
    cmd = populate(ArrayHashSpec::HashOpt, [] of String).as(ArrayHashSpec::HashOpt)
    cmd.mappings.should eq({"a" => 1})
  end

  it "raises a ParseError when the value is missing the `=` separator" do
    expect_raises(Faceplate::ParseError, /key=value/) do
      populate(ArrayHashSpec::HashOpt, ["--headers", "no-separator"])
    end
  end

  it "rejects an empty key (`=v`) but allows an empty value (`k=`)" do
    expect_raises(Faceplate::ParseError, /empty key/) do
      populate(ArrayHashSpec::HashOpt, ["--headers", "=v"])
    end
    cmd = populate(ArrayHashSpec::HashOpt, ["--headers", "k="]).as(ArrayHashSpec::HashOpt)
    cmd.headers.should eq({"k" => ""})
  end

  it "works through the short form too" do
    cmd = populate(ArrayHashSpec::HashOpt, ["-H", "k=v"]).as(ArrayHashSpec::HashOpt)
    cmd.headers.should eq({"k" => "v"})
  end

  it "uses the configured long label for missing separators" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::HashLongLabel,
      ["--header", "noequals"],
    )
    result.exit_code.should eq 2
    result.stderr.should contain "--header"
    result.stderr.should_not contain "--h:"
    result.stderr.should_not match(/--h\b/)
  end

  it "includes key context for Bool value parse failures" do
    result = Faceplate::TestRunner.run(ArrayHashSpec::HashBool, ["--header", "enabled=maybe"])
    result.exit_code.should eq 2
    result.stderr.should contain "enabled"
    result.stderr.should contain "maybe"
  end
end

describe "Array source-transition (argv overrides env, doesn't append)" do
  it "argv replaces env contributions" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvVsArgv,
      ["--tags", "argv-value"],
      env: {"TAGS" => "env-value"},
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=["argv-value"])
    result.stdout.should_not contain "env-value"
  end

  it "env alone (no argv) leaves env value in place" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvVsArgv,
      [] of String,
      env: {"TAGS" => "env-value"},
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=["env-value"])
  end

  it "multiple argv occurrences still accumulate within the argv source" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvVsArgv,
      ["--tags", "a", "--tags", "b", "--tags", "c"],
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=["a", "b", "c"])
  end

  it "preserves the declared default when env parsing fails" do
    ArrayHashSpec::CapturedArray.nums = [] of Int32
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::ArrayDefaultOnEnvError,
      [] of String,
      env: {"ARRAY_NUMS" => "bad"},
    )
    result.exit_code.should_not eq 0
    ArrayHashSpec::CapturedArray.nums.should eq [7]
  end
end

describe "env_split (collection env values)" do
  it "splits a String array on the delimiter" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvSplitArray,
      [] of String,
      env: {"SPLIT_TAGS" => "a,b,c"},
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=["a", "b", "c"])
  end

  it "parses element types per split part" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvSplitInts,
      [] of String,
      env: {"SPLIT_NUMS" => "1,2,3"},
    )
    result.success?.should be_true
    result.stdout.should contain %(nums=[1, 2, 3])
  end

  it "splits a Hash env value into key=value pairs" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvSplitHash,
      [] of String,
      env: {"SPLIT_LABELS" => "a=1,b=2"},
    )
    result.success?.should be_true
    result.stdout.should contain %(labels={"a" => "1", "b" => "2"})
  end

  it "yields a single element when the delimiter is absent" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvSplitArray,
      [] of String,
      env: {"SPLIT_TAGS" => "solo"},
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=["solo"])
  end

  it "contributes nothing for an empty env value" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvSplitArray,
      [] of String,
      env: {"SPLIT_TAGS" => ""},
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=[])
  end

  it "splits on a multi-character delimiter" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvSplitMultiChar,
      [] of String,
      env: {"SPLIT_MC" => "a::b::c"},
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=["a", "b", "c"])
  end

  it "keeps a trailing empty segment from a trailing separator" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvSplitArray,
      [] of String,
      env: {"SPLIT_TAGS" => "a,b,"},
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=["a", "b", ""])
  end

  it "lets argv replace the split env contribution" do
    result = Faceplate::TestRunner.run(
      ArrayHashSpec::EnvSplitArray,
      ["--tags", "x"],
      env: {"SPLIT_TAGS" => "a,b,c"},
    )
    result.success?.should be_true
    result.stdout.should contain %(tags=["x"])
  end
end
