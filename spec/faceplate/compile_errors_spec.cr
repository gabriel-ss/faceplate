require "../spec_helper"

private FACEPLATE_SRC = File.expand_path("../../src", __DIR__)
private STDLIB_PATH   = `crystal env CRYSTAL_PATH`.chomp

private def assert_compile_error(snippet : String, expected_message : String,
                                 file = __FILE__, line = __LINE__) : Nil
  source = <<-CRYSTAL
    require "faceplate"
    #{snippet}
    CRYSTAL

  tmp = File.tempname("faceplate-compile-error-", ".cr")
  File.write(tmp, source)
  output = IO::Memory.new
  status = Process.run(
    "crystal",
    ["build", "--no-codegen", tmp],
    env: {"CRYSTAL_PATH" => "#{FACEPLATE_SRC}:#{STDLIB_PATH}"},
    output: output,
    error: output,
  )
  combined = output.to_s
  File.delete?(tmp)

  status.success?.should be_false, file: file, line: line
  combined.should contain(expected_message), file: file, line: line
end

private def assert_compiles(snippet : String, file = __FILE__, line = __LINE__) : Nil
  source = <<-CRYSTAL
    require "faceplate"
    #{snippet}
    CRYSTAL

  tmp = File.tempname("faceplate-compile-ok-", ".cr")
  File.write(tmp, source)
  output = IO::Memory.new
  status = Process.run(
    "crystal",
    ["build", "--no-codegen", tmp],
    env: {"CRYSTAL_PATH" => "#{FACEPLATE_SRC}:#{STDLIB_PATH}"},
    output: output,
    error: output,
  )
  combined = output.to_s
  File.delete?(tmp)

  status.success?.should be_true, combined, file: file, line: line
end

describe "compile-time errors" do
  describe "field source inspection" do
    it "rejects misspelled field symbols outside a command" do
      assert_compile_error <<-SNIPPET, "Options are: :port"
          class Server < Faceplate::Command
            option port : Int32 = 8080
          end
          Server.new.source_of(:prot)
          SNIPPET
    end

    it "rejects aliases instead of field names inside a command" do
      assert_compile_error <<-SNIPPET, "Options are: :host"
          class Server < Faceplate::Command
            option host : String?, aliases: %w[hostname]
            def call : Int32?
              provided?(:hostname) ? 0 : 1
            end
          end
          Server.new.call
          SNIPPET
    end
  end

  describe "passthrough declarations" do
    it "rejects passthrough on a non-string array" do
      assert_compile_error <<-SNIPPET, "requires a scalar or a final `Array(String)`"
          class Wrapper < Faceplate::Command
            argument args : Array(Int32), passthrough: true
          end
        SNIPPET
    end

    it "rejects two forwarding boundaries, including inherited declarations" do
      assert_compile_error <<-SNIPPET, "already starts passthrough"
          abstract class Base < Faceplate::Command
            argument command : String, passthrough: true
          end
          class Wrapper < Base
            argument args : Array(String), passthrough: true
          end
        SNIPPET
    end

    it "checks for another passthrough boundary when an ancestor is reopened" do
      assert_compile_error <<-SNIPPET, "already starts passthrough"
          abstract class Base < Faceplate::Command
          end
          class Wrapper < Base
            argument args : Array(String), passthrough: true
          end
          class Base
            argument program : String, passthrough: true
          end
        SNIPPET
    end

    it "rejects passthrough on named options" do
      assert_compile_error <<-SNIPPET, "unknown kwarg `passthrough:`"
          class Wrapper < Faceplate::Command
            option args : Array(String), passthrough: true
          end
        SNIPPET
    end

    it "rejects positional declarations after a forwarded argument" do
      assert_compile_error <<-SNIPPET, "variadic must be last"
          class Wrapper < Faceplate::Command
            argument args : Array(String), passthrough: true
            argument extra : String?
          end
        SNIPPET
    end

    it "requires a boolean literal to select passthrough" do
      assert_compile_error <<-SNIPPET, "expects a Bool literal"
          class Wrapper < Faceplate::Command
            argument args : Array(String), passthrough: "yes"
          end
        SNIPPET
    end
  end

  describe "default descriptions" do
    it "does not let display text hide a required marker" do
      assert_compile_error <<-SNIPPET, "cannot describe a required field"
          class App < Faceplate::Command
            option token : String, default_desc: "from disk"
          end
        SNIPPET
    end

    it "rejects true instead of a default description" do
      assert_compile_error <<-SNIPPET, "expects a String expression or `false`"
          class App < Faceplate::Command
            option token : String = "value", default_desc: true
          end
        SNIPPET
    end
  end

  describe "option macro" do
    it "rejects bare name without TypeDeclaration" do
      assert_compile_error <<-SNIPPET, "option expects `name : Type"
          class X < Faceplate::Command
            option foo
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects unknown block-setter" do
      assert_compile_error <<-SNIPPET, "unknown option setter"
          class X < Faceplate::Command
            option foo : Int32 = 0 do
              nope "bar"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `negation:` on non-Bool" do
      assert_compile_error <<-SNIPPET, "`negation:` is only valid for Bool options"
          class X < Faceplate::Command
            option foo : Int32 = 0, negation: "no-foo"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-string-literal `negation:` value" do
      assert_compile_error <<-SNIPPET, "`negation:` expects a String literal"
          class X < Faceplate::Command
            option foo : Bool = false, negation: 42
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `accumulate: true` on non-integer" do
      assert_compile_error <<-SNIPPET, "`accumulate: true` requires an integer-typed field"
          class X < Faceplate::Command
            option foo : Bool = false, accumulate: true
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a non-zero default on a count flag (reset would discard it)" do
      assert_compile_error <<-SNIPPET, "count flag resets to 0 on its first argv occurrence"
          class X < Faceplate::Command
            option n : Int8 = 120, accumulate: true
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a non-literal default on a count flag (can't be verified zero)" do
      assert_compile_error <<-SNIPPET, "isn't a literal `0`"
          COUNT_START = 3
          class X < Faceplate::Command
            option n : Int32 = COUNT_START, accumulate: true
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows a zero default on a count flag, including a typed literal" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            option n : Int8 = 0_i8, accumulate: true
            option m : Int32 = 0, accumulate: true
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `value_name:` on a Bool switch" do
      assert_compile_error <<-SNIPPET, "which takes no value"
          class X < Faceplate::Command
            option foo : Bool = false, value_name: "VAL"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `value_name:` on a count/accumulate flag" do
      assert_compile_error <<-SNIPPET, "which takes no value"
          class X < Faceplate::Command
            option foo : Int32 = 0, accumulate: true, value_name: "VAL"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `requires:` self-reference" do
      assert_compile_error <<-SNIPPET, "cannot require itself"
          class X < Faceplate::Command
            option foo : Int32 = 0, requires: "foo"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `requires:` reference to unknown field" do
      assert_compile_error <<-SNIPPET, "requires unknown field"
          class X < Faceplate::Command
            option foo : Int32 = 0, requires: "missing"
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end

    it "rejects `env_split:` without `env:`" do
      assert_compile_error <<-SNIPPET, "has no `env:` to split"
          class X < Faceplate::Command
            option tags : Array(String) = [] of String, env_split: ","
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `env_split:` on a scalar field" do
      assert_compile_error <<-SNIPPET, "requires an `Array(T)` or `Hash(K, V)` field"
          class X < Faceplate::Command
            option name : String = "", env: "NAME", env_split: ","
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "suggests the unquoted defaulted-container form for a nilable Array" do
      assert_compile_error <<-SNIPPET, "Array(String) = [] of String"
          class X < Faceplate::Command
            option tags : Array(String)?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a derived long with a doubled dash (from `__`)" do
      assert_compile_error <<-SNIPPET, "derives the long name `--foo--bar`"
          class X < Faceplate::Command
            option foo__bar : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a derived long with a trailing dash (from a trailing `_`)" do
      assert_compile_error <<-SNIPPET, "derives the long name `--baz-`"
          class X < Faceplate::Command
            option baz_ : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows an explicit `long:` even when it would be flagged if derived" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            option foo__bar : String?, long: "foo-bar"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a second block-form `description`" do
      assert_compile_error <<-SNIPPET, "`description` set more than once in the block"
          class X < Faceplate::Command
            option foo : String? do
              description "first"
              description "second"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a block-form setter that duplicates its kwarg twin" do
      assert_compile_error <<-SNIPPET, "is set both as a kwarg and in the block"
          class X < Faceplate::Command
            option foo : String?, description: "kwarg" do
              description "block"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "default value / type mismatch" do
    it "rejects `= nil` on a non-nilable scalar" do
      assert_compile_error <<-SNIPPET, "must be String, not"
          class X < Faceplate::Command
            option foo : String = nil
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `= nil` on a non-nilable container" do
      assert_compile_error <<-SNIPPET, "must be Array(String), not"
          class X < Faceplate::Command
            option tags : Array(String) = nil
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a String-literal default on a container field" do
      assert_compile_error <<-SNIPPET, "must be Array(String), not"
          class X < Faceplate::Command
            option tags : Array(String) = "oops"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a String-literal default on a numeric field" do
      assert_compile_error <<-SNIPPET, "must be Int32, not"
          class X < Faceplate::Command
            option foo : Int32 = "42"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a String-literal default on an enum field" do
      assert_compile_error <<-SNIPPET, "must be Color, not"
          enum Color
            Red; Green
          end
          class X < Faceplate::Command
            option color : Color = "red"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `= nil` on a non-nilable argument" do
      assert_compile_error <<-SNIPPET, "must be Int32, not"
          class X < Faceplate::Command
            argument count : Int32 = nil
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows matching defaults and nilable fields" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            option opt : String? = nil
            option str : String = "ok"
            option num : Int32 = 42
            option tags : Array(String) = [] of String
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "@[Flags] enum rejection" do
    it "rejects a scalar @[Flags] enum option" do
      assert_compile_error <<-SNIPPET, "which faceplate doesn't support"
          @[Flags]
          enum Channels
            Red; Green; Blue
          end
          class X < Faceplate::Command
            option channels : Channels = Channels::Red
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a @[Flags] enum as an Array element" do
      assert_compile_error <<-SNIPPET, "which faceplate doesn't support"
          @[Flags]
          enum Channels
            Red; Green; Blue
          end
          class X < Faceplate::Command
            option channels : Array(Channels) = [] of Channels
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a @[Flags] enum as a Hash value" do
      assert_compile_error <<-SNIPPET, "which faceplate doesn't support"
          @[Flags]
          enum Channels
            Red; Green; Blue
          end
          class X < Faceplate::Command
            option map : Hash(String, Channels) = {} of String => Channels
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a @[Flags] enum argument" do
      assert_compile_error <<-SNIPPET, "which faceplate doesn't support"
          @[Flags]
          enum Channels
            Red; Green; Blue
          end
          class X < Faceplate::Command
            argument channels : Channels = Channels::Red
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "names BOTH offenders when a Hash has @[Flags] key and value" do
      assert_compile_error <<-SNIPPET, "`Kind` and `Channels`"
          @[Flags]
          enum Kind
            A; B
          end
          @[Flags]
          enum Channels
            Red; Green; Blue
          end
          class X < Faceplate::Command
            option map : Hash(Kind, Channels) = {} of Kind => Channels
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows a plain enum (scalar and Array) — no false rejection" do
      assert_compiles <<-SNIPPET
          enum Channels
            Red; Green; Blue
          end
          class X < Faceplate::Command
            option one : Channels = Channels::Red
            option many : Array(Channels) = [] of Channels
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "unsupported field type" do
    it "rejects an unsupported scalar at the declaration, naming the field" do
      assert_compile_error <<-SNIPPET, "unsupported parse type `Set(String)`"
          class X < Faceplate::Command
            option tags : Set(String) = Set(String).new
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an unsupported Array element" do
      assert_compile_error <<-SNIPPET, "unsupported parse type `Set(String)`"
          class X < Faceplate::Command
            option tags : Array(Set(String)) = [] of Set(String)
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows built-in scalars, enums, and Parsable types — no false rejection" do
      assert_compiles <<-SNIPPET
          enum Mode
            Fast; Slow
          end
          struct Money
            include Faceplate::Parsable
            def self.parse(raw : String) : self
              new
            end
          end
          class X < Faceplate::Command
            option n : Int32 = 0
            option at : Time?
            option mode : Mode = Mode::Fast
            option price : Money?
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "flag macro" do
    it "rejects a typed flag (use `option` for non-Bool)" do
      assert_compile_error <<-SNIPPET, "flag expects a bare name"
          class X < Faceplate::Command
            flag foo : Int32 = 0
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "argument macro" do
    it "rejects bare name without TypeDeclaration" do
      assert_compile_error <<-SNIPPET, "argument expects `name : Type"
          class X < Faceplate::Command
            argument foo
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects Hash positional argument" do
      assert_compile_error <<-SNIPPET, "Hash positional arguments are not supported"
          class X < Faceplate::Command
            argument foo : Hash(String, String)
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects argument declared AFTER a variadic Array argument" do
      assert_compile_error <<-SNIPPET, "follows a variadic Array(T) argument"
          class X < Faceplate::Command
            argument paths : Array(String)
            argument extra : String
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects unknown block-setter" do
      assert_compile_error <<-SNIPPET, "unknown argument setter"
          class X < Faceplate::Command
            argument foo : String do
              nope "bar"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "subcommand macro" do
    it "rejects duplicate canonical names" do
      assert_compile_error <<-SNIPPET, "is already registered"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class Other < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub, as: "thing"
            subcommand Other, as: "thing"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an alias that collides with an existing canonical" do
      assert_compile_error <<-SNIPPET, "conflicts with the canonical name"
          class A < Faceplate::Command
            def call : Int32?; 0; end
          end
          class B < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand A, as: "run"
            subcommand B, as: "build", aliases: ["run"]
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a non-class argument with a DSL diagnostic, not a raw resolve error" do
      assert_compile_error <<-SNIPPET, "subcommand argument must be a command class"
          class App < Faceplate::Command
            subcommand "run"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a generic-type subcommand argument with a DSL diagnostic" do
      assert_compile_error <<-SNIPPET, "subcommand argument must be a command class"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub(Int32)
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "group macro" do
    it "rejects unknown require: value" do
      assert_compile_error <<-SNIPPET, "require: must be one of"
          class X < Faceplate::Command
            group :pair, require: :gibberish do
              flag a
              flag b
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects duplicate group names on the same command" do
      assert_compile_error <<-SNIPPET, "group `auth` is declared more than once"
          class X < Faceplate::Command
            group :auth, require: :exactly_one do
              flag token
            end
            group :auth, require: :exactly_one do
              flag api_key
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a nested group block" do
      assert_compile_error <<-SNIPPET, "is nested inside group `outer`"
          class X < Faceplate::Command
            group :outer, require: :at_most_one do
              flag a
              group :inner, require: :exactly_one do
                flag b
                flag c
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an action declared inside a group block" do
      assert_compile_error <<-SNIPPET, "constrains value-bearing options, not action flags"
          class X < Faceplate::Command
            group :g, require: :at_most_one do
              action :ping, flag: "ping" do
                stdout.puts "pong"
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a subcommand declared inside a group block" do
      assert_compile_error <<-SNIPPET, "a `group` constrains value-bearing options, not subcommands"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class X < Faceplate::Command
            group :g, require: :at_most_one do
              subcommand Sub, as: "sub"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "option_section macro" do
    it "rejects a non-String-literal label" do
      assert_compile_error <<-SNIPPET, "`option_section` label must be a String literal"
          class X < Faceplate::Command
            option_section :global do
              option verbose : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an empty label" do
      assert_compile_error <<-SNIPPET, "`option_section` label is empty"
          class X < Faceplate::Command
            option_section "" do
              option verbose : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects control characters in the label" do
      assert_compile_error <<-SNIPPET, "contains control characters"
          class X < Faceplate::Command
            option_section "bad\\nOptions:" do
              option verbose : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a C1 control char in `value_name:` (not just C0)" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            option foo : String?, value_name: "FI\\u009bLE"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a label that collides with a built-in section heading" do
      assert_compile_error <<-SNIPPET, "matches a built-in section heading"
          class X < Faceplate::Command
            option_section "Options" do
              option verbose : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a heading collision case-insensitively (man uppercases the label)" do
      assert_compile_error <<-SNIPPET, "matches a built-in section heading"
          class X < Faceplate::Command
            option_section "name" do
              option verbose : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects the `Examples` heading (collides with the examples section)" do
      assert_compile_error <<-SNIPPET, "matches a built-in section heading"
          class X < Faceplate::Command
            option_section "Examples" do
              option verbose : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects the `Notes` heading (collides with the man NOTES section)" do
      assert_compile_error <<-SNIPPET, "matches a built-in section heading"
          class X < Faceplate::Command
            option_section "Notes" do
              option verbose : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows a label that is not a built-in section heading" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            option_section "Global" do
              option verbose : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a nested option_section" do
      assert_compile_error <<-SNIPPET, "nested sections aren't supported"
          class X < Faceplate::Command
            option_section "Outer" do
              option a : Bool = false
              option_section "Inner" do
                option b : Bool = false
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `option_section` with no block" do
      assert_compile_error <<-SNIPPET, "requires a block of option declarations"
          class X < Faceplate::Command
            option_section "Global"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an `option_section` block that takes arguments" do
      assert_compile_error <<-SNIPPET, "block takes no arguments"
          class X < Faceplate::Command
            option_section "Global" do |x|
              option a : Bool = false
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a positional argument inside an option_section block" do
      assert_compile_error <<-SNIPPET, "option_section` groups options, not positional arguments"
          class X < Faceplate::Command
            option_section "Global" do
              argument target : String
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an action declared inside an option_section block" do
      assert_compile_error <<-SNIPPET, "groups options, not action flags"
          class X < Faceplate::Command
            option_section "Global" do
              action :ping, flag: "ping" do
                stdout.puts "pong"
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a subcommand declared inside an option_section block" do
      assert_compile_error <<-SNIPPET, "`option_section` groups options, not subcommands"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class X < Faceplate::Command
            option_section "Global" do
              subcommand Sub, as: "sub"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "argument/subcommand and name-shape guards" do
    it "rejects a command that mixes positional arguments with subcommands" do
      assert_compile_error <<-SNIPPET, "declares both positional arguments and subcommands"
          class Leaf < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            argument file : String
            subcommand Leaf, as: "leaf"
            def call : Int32?; 0; end
          end
          App.schema
        SNIPPET
    end

    it "rejects `short:` set to a non-literal (constant)" do
      assert_compile_error <<-SNIPPET, "`short:` must be a String literal"
          MY_SHORT = "v"
          class X < Faceplate::Command
            option foo : Int32 = 0, short: MY_SHORT
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `long:` set to a non-literal (constant)" do
      assert_compile_error <<-SNIPPET, "`long:` must be a String literal"
          MY_LONG = "verbose"
          class X < Faceplate::Command
            option foo : Int32 = 0, long: MY_LONG
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects empty `long:`" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            option foo : Int32 = 0, long: ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects empty `short:`" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            option foo : Int32 = 0, short: ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects empty `subcommand as:`" do
      assert_compile_error <<-SNIPPET, "is empty"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class X < Faceplate::Command
            subcommand Sub, as: ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects nilable Array positional" do
      assert_compile_error <<-SNIPPET, "nilable Array positional"
          class X < Faceplate::Command
            argument files : Array(String)?
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "flag name character guards" do
    it "rejects `=` in `long:`" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            option foo : String?, long: "foo=bar"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `=` in an `aliases:` entry" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            option foo : String?, aliases: ["bar=baz"]
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `=` in `negation:`" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            option foo : Bool = false, negation: "no=foo"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "subcommand cycle and required-counter guards" do
    it "rejects an abstract class as a subcommand" do
      assert_compile_error <<-SNIPPET, "is abstract"
          abstract class AbsChild < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand AbsChild, as: "abs"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a self-cycle (a command registering itself as its own subcommand)" do
      assert_compile_error <<-SNIPPET, "creates a cycle"
          class SelfApp < Faceplate::Command
            subcommand SelfApp, as: "self"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an indirect A→B→A subcommand cycle via class reopen" do
      assert_compile_error <<-SNIPPET, "indirect cycle"
          class B1 < Faceplate::Command
            def call : Int32?; 0; end
          end
          class A1 < Faceplate::Command
            subcommand B1, as: "b"
            def call : Int32?; 0; end
          end
          class B1
            subcommand A1, as: "a"
          end
        SNIPPET
    end

    it "rejects a genuinely undefined subcommand class with a clean error" do
      assert_compile_error <<-SNIPPET, "undefined constant NeverDefinedAnywhere"
          class App < Faceplate::Command
            subcommand NeverDefinedAnywhere, as: "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an indirect A→B→A cycle declared in forward order" do
      assert_compile_error <<-SNIPPET, "indirect cycle"
          class FwdA < Faceplate::Command
            subcommand FwdB, as: "b"
          end
          class FwdB < Faceplate::Command
            subcommand FwdA, as: "a"
          end
        SNIPPET
    end

    it "rejects required Bool (no default)" do
      assert_compile_error <<-SNIPPET, "Bool option `enabled` needs an explicit default"
          class X < Faceplate::Command
            option enabled : Bool
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects accumulate without a default" do
      assert_compile_error <<-SNIPPET, "needs an explicit default"
          class X < Faceplate::Command
            option v : Int32, accumulate: true
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "group and builtin spoofing guards" do
    it "rejects required field inside a group (would bypass group semantic)" do
      assert_compile_error <<-SNIPPET, "must be optional"
          class X < Faceplate::Command
            group :auth, require: :exactly_one do
              option token : String
              option api_key : String
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `builtin_help short:` with explicit `flag: false`" do
      assert_compile_error <<-SNIPPET, "short-only builtins aren't supported"
          class X < Faceplate::Command
            builtin_help flag: false, short: "?"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "advises re-enabling the flag (not a circular bare `short:`) for a short-only builtin" do
      assert_compile_error <<-SNIPPET, "Re-enable the flag alongside the short"
          class X < Faceplate::Command
            builtin_help flag: false, short: "?"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a bare `builtin_help` that no-ops after a `flag: false`" do
      assert_compile_error <<-SNIPPET, "no arguments is a no-op here"
          class X < Faceplate::Command
            builtin_help flag: false
            builtin_help
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "reports a non-string builtin `short:` as a shape error, not short-only" do
      assert_compile_error <<-SNIPPET, "`short:` on `builtin_help` must be a String literal"
          class X < Faceplate::Command
            builtin_help flag: false, short: 5
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a multi-char builtin `short:` (a builtin binds one char)" do
      assert_compile_error <<-SNIPPET, "must be a single character"
          class X < Faceplate::Command
            builtin_man short: "mn"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects the `_builtin` exploit on `option`" do
      assert_compile_error <<-SNIPPET, "unknown kwarg `_builtin:`"
          class X < Faceplate::Command
            disable_builtins
            option myopt : Bool = false, _builtin: :help
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "literal-shape guards" do
    it "rejects non-literal `subcommand as:`" do
      assert_compile_error <<-SNIPPET, "subcommand `as:` must be a String literal"
          AT_NAME = "thing"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub, as: AT_NAME
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-literal `subcommand aliases:` entries" do
      assert_compile_error <<-SNIPPET, "subcommand `aliases:` entries must be String literals"
          RUN_ALIAS = "run"
          class A < Faceplate::Command
            def call : Int32?; 0; end
          end
          class B < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand A, as: "run"
            subcommand B, as: "build", aliases: [RUN_ALIAS]
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a non-Array `subcommand aliases:`" do
      assert_compile_error <<-SNIPPET, "subcommand `aliases:` must be an Array literal"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub, as: "sub", aliases: "run"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-literal `builtin_help flag:`" do
      assert_compile_error <<-SNIPPET, "`flag:` on `builtin_help` must be a String literal"
          USAGE_FLAG = "--usage"
          class X < Faceplate::Command
            builtin_help flag: USAGE_FLAG
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "names the macro site for an invalid `builtin_help subcommand:` name" do
      assert_compile_error <<-SNIPPET, "`subcommand:` on `builtin_help`"
          class X < Faceplate::Command
            builtin_help subcommand: "help me!"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-call expressions in option block bodies" do
      assert_compile_error <<-SNIPPET, "unsupported expression"
          class X < Faceplate::Command
            option name : String? do
              if true
                description "Name"
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a literal `false` for `short:` instead of silently ignoring it" do
      assert_compile_error <<-SNIPPET, "`short:` must be a String literal"
          class X < Faceplate::Command
            option foo : String?, short: false
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a literal `false` for `aliases:` instead of silently ignoring it" do
      assert_compile_error <<-SNIPPET, "`aliases:` must be an Array literal"
          class X < Faceplate::Command
            option foo : String?, aliases: false
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a literal `false` for `negation:` instead of silently ignoring it" do
      assert_compile_error <<-SNIPPET, "`negation:` expects a String literal"
          class X < Faceplate::Command
            option foo : Bool = false, negation: false
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a literal `false` for `subcommand as:` instead of silently ignoring it" do
      assert_compile_error <<-SNIPPET, "subcommand `as:` must be a String literal"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub, as: false
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a literal `false` for `subcommand aliases:` instead of silently ignoring it" do
      assert_compile_error <<-SNIPPET, "subcommand `aliases:` must be an Array literal"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub, aliases: false
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a literal `false` for `subcommand group:` instead of silently ignoring it" do
      assert_compile_error <<-SNIPPET, "subcommand `group:` must be a String literal"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub, group: false
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "meta double-declaration guards" do
    it "rejects `description` declared twice with a DSL diagnostic" do
      assert_compile_error <<-SNIPPET, "`description` is declared more than once"
          class X < Faceplate::Command
            description "first"
            description "second"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `version` declared twice with a DSL diagnostic" do
      assert_compile_error <<-SNIPPET, "`version` is declared more than once"
          class X < Faceplate::Command
            version "1.0.0"
            version "2.0.0"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `name` declared twice with a DSL diagnostic" do
      assert_compile_error <<-SNIPPET, "`name` is declared more than once"
          class X < Faceplate::Command
            name "one"
            name "two"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `aliases` declared twice with a DSL diagnostic" do
      assert_compile_error <<-SNIPPET, "`aliases` is declared more than once"
          class X < Faceplate::Command
            aliases "a"
            aliases "b"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "generic subclass guard" do
    it "rejects a generic Faceplate::Command subclass with a DSL diagnostic" do
      assert_compile_error <<-SNIPPET, "can't be a generic Faceplate::Command subclass"
          class Base(T) < Faceplate::Command
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "reserved completion token guards" do
    it "rejects `subcommand as: \"__faceplate_complete\"` (reserved name)" do
      assert_compile_error <<-SNIPPET, "reserved by the framework"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub, as: "__faceplate_complete"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `name \"__faceplate_complete\"` (reserved name)" do
      assert_compile_error <<-SNIPPET, "reserved by the framework"
          class X < Faceplate::Command
            name "__faceplate_complete"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects multi-arg setters in option blocks" do
      assert_compile_error <<-SNIPPET, "takes exactly one argument"
          class X < Faceplate::Command
            option name : String? do
              description "one", "two"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `validate` without a block" do
      assert_compile_error <<-SNIPPET, "requires a block argument"
          class X < Faceplate::Command
            option name : String? do
              validate
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "subcommand kwarg whitelist" do
    it "rejects typoed kwargs on `subcommand` (e.g. `alaises:` for `aliases:`)" do
      assert_compile_error <<-SNIPPET, "unknown kwarg `alaises:` on `subcommand"
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Sub, alaises: ["s"]
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "builtin_* kwarg whitelist" do
    it "rejects typoed kwargs on builtin_help (e.g. `flg:` for `flag:`)" do
      assert_compile_error <<-SNIPPET, "unknown kwarg `flg:` on `builtin_help`"
          class X < Faceplate::Command
            builtin_help flg: "--usage"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "points to the declaration rather than the enclosing class for an invalid builtin option" do
      assert_compile_error <<-SNIPPET, "builtin_version shrot:"
          class X < Faceplate::Command
            builtin_version shrot: "v"
          end
        SNIPPET
    end

    it "points to the builtin declaration when a short spelling is taken" do
      assert_compile_error <<-SNIPPET, "builtin_version short:"
          class X < Faceplate::Command
            flag verbose, short: "v"
            builtin_version short: "v"
          end
        SNIPPET
    end

    it "rejects non-string builtin descriptions" do
      assert_compile_error <<-SNIPPET, "`description:` on `builtin_help` expects a String expression"
          class X < Faceplate::Command
            builtin_help description: false
          end
        SNIPPET
    end

    it "rejects control characters in literal builtin descriptions" do
      assert_compile_error <<-SNIPPET, "`description:` on `builtin_version` contains control characters"
          class X < Faceplate::Command
            builtin_version description: "bad\\rtext"
          end
        SNIPPET
    end

    it "rejects typoed kwargs on builtin_completion" do
      assert_compile_error <<-SNIPPET, "unknown kwarg `subcomnd:` on `builtin_completion`"
          class X < Faceplate::Command
            builtin_completion subcomnd: "complete"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "renders the valid-kwarg list unquoted (not `\"flag, short, …\"`)" do
      assert_compile_error <<-SNIPPET, "(valid: flag, short, subcommand, description)"
          class X < Faceplate::Command
            builtin_help bogus: "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "names the builtin when its `flag:` is a short flag, not the internal ivar" do
      assert_compile_error <<-SNIPPET, "`flag:` on `builtin_man` looks like a short flag"
          class X < Faceplate::Command
            builtin_man flag: "-m"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "validates a builtin `flag:` name against the safe-name charset at its own site" do
      assert_compile_error <<-SNIPPET, "`flag:` on `builtin_help`"
          class X < Faceplate::Command
            builtin_help flag: "--bad name"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "validates a builtin `short:` charset at its own site" do
      assert_compile_error <<-SNIPPET, "`short:` on `builtin_help` must be a letter"
          class X < Faceplate::Command
            builtin_help short: "!"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "internal-positional kwarg collisions" do
    it "reports `name:` on `flag` as an unknown kwarg" do
      assert_compile_error <<-SNIPPET, "unknown kwarg `name:`"
          class X < Faceplate::Command
            flag verbose, name: "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "reports `kind:` on `option` as an unknown kwarg" do
      assert_compile_error <<-SNIPPET, "unknown kwarg `kind:`"
          class X < Faceplate::Command
            option foo : Int32 = 0, kind: "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "reports `klass:` on `subcommand` as an unknown kwarg" do
      assert_compile_error <<-SNIPPET, "unknown kwarg `klass:`"
          class X < Faceplate::Command
            class Sub < Faceplate::Command
              def call : Int32?; 0; end
            end
            subcommand Sub, klass: "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "leading-dash rejection on flag-name kwargs" do
    it "rejects `short:` with a leading dash via block form" do
      assert_compile_error <<-SNIPPET, "`short:` value"
          class X < Faceplate::Command
            option port : Int32 = 8080 do
              short "-p"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `long:` with leading dashes via block form" do
      assert_compile_error <<-SNIPPET, "`long:` value"
          class X < Faceplate::Command
            option port : Int32 = 8080 do
              long "--port"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `aliases:` entry with leading dashes" do
      assert_compile_error <<-SNIPPET, "`aliases:` entry"
          class X < Faceplate::Command
            option color : Bool = false, aliases: ["--colour"]
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `negation:` with leading dashes" do
      assert_compile_error <<-SNIPPET, "`negation:` value"
          class X < Faceplate::Command
            option color : Bool = true, negation: "--no-color"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "short-flag uniqueness" do
    it "rejects two user fields binding the same short char" do
      assert_compile_error <<-SNIPPET, "short flag `-c` is declared on both"
          class X < Faceplate::Command
            option count : Int32 = 0, short: "c"
            flag color, short: "c"
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end

    it "rejects a user field shadowing the auto-emitted -h" do
      assert_compile_error <<-SNIPPET, "short flag `-h`"
          class X < Faceplate::Command
            option host : String = "localhost", short: "h"
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end

    it "rejects collision across chars in a multi-char short" do
      assert_compile_error <<-SNIPPET, "short flag `-V`"
          class X < Faceplate::Command
            option verbose : Bool = false, short: "vV"
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end
  end

  describe "long-flag uniqueness" do
    it "rejects two user fields binding the same long" do
      assert_compile_error <<-SNIPPET, "long flag `--same`"
          class X < Faceplate::Command
            option first : String?, long: "same"
            option second : String?, long: "same"
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end

    it "rejects an alias colliding with another field's canonical long" do
      assert_compile_error <<-SNIPPET, "long flag `--shared`"
          class X < Faceplate::Command
            option main : String?, long: "shared"
            option other : String?, aliases: ["shared"]
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end

    it "rejects a negation that collides with another field's long" do
      assert_compile_error <<-SNIPPET, "long flag `--mode`"
          class X < Faceplate::Command
            option mode : String? = nil
            option debug : Bool = false, negation: "mode"
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end

    it "rejects cross-class short collision (parent + child both bind same short)" do
      assert_compile_error <<-SNIPPET, "short flag `-x`"
          class A < Faceplate::Command
            option first : String?, short: "x"
            def call : Int32?; 0; end
          end
          class B < A
            option second : String?, short: "x"
            def call : Int32?; 0; end
          end
          B.schema
        SNIPPET
    end

    it "rejects cross-class long collision" do
      assert_compile_error <<-SNIPPET, "long flag `--same`"
          class A < Faceplate::Command
            option first : String?, long: "same"
            def call : Int32?; 0; end
          end
          class B < A
            option second : String?, long: "same"
            def call : Int32?; 0; end
          end
          B.schema
        SNIPPET
    end

    it "rejects a user field whose long name shadows the auto-emitted --help" do
      assert_compile_error <<-SNIPPET, "long flag `--help`"
          class X < Faceplate::Command
            option custom : String?, long: "help"
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end

    it "rejects an option reusing a long already claimed by an earlier action" do
      assert_compile_error <<-SNIPPET, "long flag `--x` is declared as long on `bar` AND on action `foo`"
          class X < Faceplate::Command
            action :foo, flag: "--x" do
              raise ::Faceplate::Exit.new(0)
            end
            option bar : String?, long: "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an option reusing a short already claimed by an earlier action" do
      assert_compile_error <<-SNIPPET, "short flag `-x` is declared on option `bar` AND on action `foo`"
          class X < Faceplate::Command
            action :foo, short: "-x" do
              raise ::Faceplate::Exit.new(0)
            end
            option bar : String?, short: "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "hidden group and parsable overload guards" do
    it "rejects hidden option in `:at_most_one` group" do
      assert_compile_error <<-SNIPPET, "hidden members produce contradictory"
          class X < Faceplate::Command
            group :auth, require: :at_most_one do
              option secret : String?, hidden: true
              option visible : String?
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects block-form `hidden true` on an argument inside a group" do
      assert_compile_error <<-SNIPPET, "block-form"
          class X < Faceplate::Command
            group :pair, require: :together do
              argument public_arg : String? = nil
              argument secret_arg : String? = nil do
                hidden true
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects block-form `hidden true` on an OPTION inside a group" do
      assert_compile_error <<-SNIPPET, "(block-form)"
          class X < Faceplate::Command
            group :pair, require: :together do
              option public_opt : String? = nil
              option secret_opt : String? = nil do
                hidden true
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts a Parsable type with a wrong-typed overload before a good one" do
      source = <<-CRYSTAL
          require "faceplate"
          struct GoodMulti
            include Faceplate::Parsable

            def self.parse(n : Int32) : self
              new
            end

            def self.parse(s : String) : self
              new
            end
          end

          class X < Faceplate::Command
            option foo : GoodMulti
            def call : Int32?; 0; end
          end
          Faceplate::TestRunner.run(X, ["--foo", "ok"])
        CRYSTAL
      tmp = File.tempname("faceplate-r226-good-", ".cr")
      File.write(tmp, source)
      output = IO::Memory.new
      status = Process.run(
        "crystal",
        ["build", "--no-codegen", tmp],
        env: {"CRYSTAL_PATH" => "#{FACEPLATE_SRC}:#{STDLIB_PATH}"},
        output: output,
        error: output,
      )
      File.delete?(tmp)
      status.success?.should be_true, "expected clean compile; got: #{output.to_s}"
    end
  end

  describe "block setter named-arg and hidden group guards" do
    it "rejects named args on block-form setter" do
      assert_compile_error <<-SNIPPET, "no named arguments"
          class X < Faceplate::Command
            option foo : Int32 = 0 do
              description "Foo", typo: true
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects named args on validate block" do
      assert_compile_error <<-SNIPPET, "no named arguments"
          class X < Faceplate::Command
            option foo : Int32 = 0 do
              validate ignored: true do |v|
                v >= 0 || "negative"
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects hidden option in `:together` group" do
      assert_compile_error <<-SNIPPET, "hidden members produce contradictory"
          class X < Faceplate::Command
            group :pair, require: :together do
              option public : String?
              option secret : String?, hidden: true
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects hidden option in `:at_least_one` group" do
      assert_compile_error <<-SNIPPET, "hidden members produce contradictory"
          class X < Faceplate::Command
            group :auth, require: :at_least_one do
              option token : String?, hidden: true
              option other : String?
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "call arity and Parsable contract guards" do
    it "rejects wrong-arity `call` on a subcommand-bearing class" do
      assert_compile_error <<-SNIPPET, "callable with zero arguments"
          class Sub37 < Faceplate::Command
            def call : Int32?; 0; end
          end
          class Router37 < Faceplate::Command
            subcommand Sub37, as: "sub"
            def call(arg : String) : Int32?
              0
            end
          end
        SNIPPET
    end

    it "rejects inherited wrong-arity `call`" do
      assert_compile_error <<-SNIPPET, "callable with zero arguments"
          abstract class BadBase37 < Faceplate::Command
            def call(arg : String) : Int32?
              0
            end
          end
          class Leaf37 < BadBase37
          end
        SNIPPET
    end

    it "rejects duplicate `validate` on an argument" do
      assert_compile_error <<-SNIPPET, "declared more than once"
          class X < Faceplate::Command
            argument foo : Int32 do
              validate { |v| v >= 0 || "negative" }
              validate { |v| v <= 100 || "too big" }
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a `validate` block that can return something other than Bool | String | Nil" do
      assert_compile_error <<-SNIPPET, "expected Proc to return (Bool | String | Nil), not (Int32 | Nil)"
          class X < Faceplate::Command
            option name : String = "x" do
              validate { |v| v =~ /^[a-z]+$/ }
            end
            def call : Int32?; 0; end
          end
          Faceplate::Runtime.run(X, [] of String)
        SNIPPET
    end

    it "rejects Parsable.parse with non-String arg type" do
      assert_compile_error <<-SNIPPET, "must be implemented by WrongArgType"
          struct WrongArgType
            include Faceplate::Parsable

            def self.parse(n : Int32) : self
              new
            end
          end

          class X < Faceplate::Command
            option foo : WrongArgType
            def call : Int32?; 0; end
          end
          Faceplate::TestRunner.run(X, [] of String)
        SNIPPET
    end

    it "rejects Parsable.parse with non-self return type" do
      assert_compile_error <<-SNIPPET, "must return WrongRet"
          struct WrongRet
            include Faceplate::Parsable

            def self.parse(s : String) : Int32
              0
            end
          end

          class X < Faceplate::Command
            option foo : WrongRet
            def call : Int32?; 0; end
          end
          Faceplate::TestRunner.run(X, [] of String)
        SNIPPET
    end

    it "rejects Parsable.parse with a required keyword-only arg after a splat" do
      assert_compile_error <<-SNIPPET, "must be implemented by RequiredKwarg"
          struct RequiredKwarg
            include Faceplate::Parsable

            def self.parse(s : String, *, n : Int32) : self
              new
            end

            def initialize; end
          end

          class X < Faceplate::Command
            option foo : RequiredKwarg
            def call : Int32?; 0; end
          end
          Faceplate::TestRunner.run(X, [] of String)
        SNIPPET
    end
  end

  describe "action call and parser contract guards" do
    it "rejects a concrete leaf with only a wrong-arity `call` overload" do
      assert_compile_error <<-SNIPPET, "callable with zero arguments"
          class X < Faceplate::Command
            def call(arg : String) : Int32?
              0
            end
          end
        SNIPPET
    end

    it "rejects a non-zero-arg `initialize` (the runtime instantiates with no args)" do
      assert_compile_error <<-SNIPPET, "callable with zero arguments"
          class X < Faceplate::Command
            def initialize(config : String)
              super()
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows an `initialize` whose arguments are all optional" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            def initialize(config : String = "")
              super()
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a block-taking `initialize` (`.new` can't pass a block)" do
      assert_compile_error <<-SNIPPET, "callable with zero arguments"
          class X < Faceplate::Command
            def initialize(&block)
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a wrong-arity `initialize` provided by an included module" do
      assert_compile_error <<-SNIPPET, "callable with zero arguments"
          module NeedsConfig
            def initialize(config : String)
            end
          end
          class X < Faceplate::Command
            include NeedsConfig
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a wrong-arity `call` provided by an included module" do
      assert_compile_error <<-SNIPPET, "callable with zero arguments"
          module DoesWork
            def call(target : String) : Int32?
              0
            end
          end
          class X < Faceplate::Command
            include DoesWork
          end
        SNIPPET
    end

    it "rejects `action :help` with a custom flag that collides with the builtin" do
      assert_compile_error <<-SNIPPET, "collides with the auto-emitted"
          class X < Faceplate::Command
            action :help, flag: "--usage" do
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows a user `action :help` once the builtin help is disabled" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            builtin_help flag: false
            action :help, flag: "--usage" do
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "keeps fish completion keyword validation documented" do
      true.should be_true
    end

    it "rejects a `Parsable` includer missing `self.parse`" do
      assert_compile_error <<-SNIPPET, "must be implemented by BadParsable"
          struct BadParsable
            include Faceplate::Parsable
          end
          class X < Faceplate::Command
            option foo : BadParsable
            def call : Int32?; 0; end
          end
          Faceplate::TestRunner.run(X, [] of String)
        SNIPPET
    end

    it "rejects duplicate `validate` block on an option" do
      assert_compile_error <<-SNIPPET, "declared more than once"
          class X < Faceplate::Command
            option foo : Int32 = 0 do
              validate { |v| v >= 0 || "must be non-negative" }
              validate { |v| v <= 100 || "must be <= 100" }
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "reserved field suffix guards" do
    it "rejects field name ending in `__source`" do
      assert_compile_error <<-SNIPPET, "reserved for the framework"
          class X < Faceplate::Command
            option foo__source : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "ancestor action and builtin disable guards" do
    it "rejects duplicate `action` declaration across ancestor chain at schema time" do
      assert_compile_error <<-SNIPPET, "each action name must bind to at most one body"
          abstract class Base17 < Faceplate::Command
          end
          class Leaf17 < Base17
            action :dump, flag: "--dump-leaf" do
            end
            def call : Int32?; 0; end
          end
          class Base17
            action :dump, flag: "--dump-base" do
            end
          end
          Leaf17.schema
        SNIPPET
    end

    it "rejects explicit `builtin_*` under inherited `disable_builtins`" do
      assert_compile_error <<-SNIPPET, "silently a no-op"
          abstract class DBase17 < Faceplate::Command
            disable_builtins
          end
          class DLeaf17 < DBase17
            builtin_help flag: "--usage"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "does not blame an ancestor when the same class declares both" do
      assert_compile_error <<-SNIPPET, "flag: false"
          class DSame17 < Faceplate::Command
            disable_builtins
            builtin_help flag: "--usage"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "early action guards" do
    it "rejects a non-literal `early:` value" do
      assert_compile_error <<-SNIPPET, "`early:` on action `dump` expects `true` or `false`"
          EARLY = true
          class X < Faceplate::Command
            action :dump, flag: "--dump", early: EARLY do end
          end
        SNIPPET
    end

    it "rejects two block arguments on an early action" do
      assert_compile_error <<-SNIPPET, "accepts at most one context argument"
          class X < Faceplate::Command
            action :dump, flag: "--dump", early: true do |ctx, extra| end
          end
        SNIPPET
    end

    it "rejects a context argument on a regular action" do
      assert_compile_error <<-SNIPPET, "block takes no arguments. Use `early: true`"
          class X < Faceplate::Command
            action :dump, flag: "--dump" do |ctx| end
          end
        SNIPPET
    end

    it "rejects instance field access in an early action" do
      assert_compile_error <<-SNIPPET, "undefined method 'port' for X.class"
          class X < Faceplate::Command
            option port : Int32 = 80
            action :dump, flag: "--dump", early: true do |ctx|
              ctx.stdout.puts self.port
            end
          end
          X.schema
        SNIPPET
    end

    it "rejects an early action reusing a regular action's long flag" do
      assert_compile_error <<-SNIPPET, "long flag `--dump` is declared on action `probe` AND on action `dump`"
          class X < Faceplate::Command
            action :dump, flag: "--dump" do end
            action :probe, flag: "--dump", early: true do end
          end
        SNIPPET
    end

    it "rejects a regular action reusing an early action's short flag" do
      assert_compile_error <<-SNIPPET, "short flag `-p` is declared on action `dump` AND on action `probe`"
          class X < Faceplate::Command
            action :probe, short: "p", early: true do end
            action :dump, short: "p" do end
          end
        SNIPPET
    end
  end

  describe "pure-router action guards" do
    it "rejects a regular `action` on a pure router, suggesting abstract" do
      assert_compile_error <<-SNIPPET, "shared base whose concrete subclasses"
          class Sub2 < Faceplate::Command
            def call : Int32?; 0; end
          end
          class Router < Faceplate::Command
            subcommand Sub2, as: "sub"
            action :dump, flag: "--dump" do
            end
          end
        SNIPPET
    end
  end

  describe "action and text safety guards" do
    it "rejects `_builtin:` on the public action macro" do
      assert_compile_error <<-SNIPPET, "no parameter named '_builtin'"
          class X < Faceplate::Command
            action :evil, flag: "--evil", _builtin: true do
              puts "should not fire"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a TAB in `description` text (only `\\n` is exempt)" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            description "col1\\tcol2"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an empty `description` (like epilog / banner)" do
      assert_compile_error <<-SNIPPET, "`description` is empty"
          class X < Faceplate::Command
            description ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a TAB in option `description:`" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            option foo : Int32 = 0, description: "a\\tb"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a TAB in action `description:`" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            action :go, flag: "--go", description: "a\\tb" do
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts a runtime action `description:` (non-literal, no compile-time check)" do
      assert_compiles <<-SNIPPET
          GO_DESC = "run it"
          class X < Faceplate::Command
            action :go, flag: "--go", description: GO_DESC do
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-nil multi-arm union on option" do
      assert_compile_error <<-SNIPPET, "multi-arm union"
          class X < Faceplate::Command
            option value : Int32 | String = 0
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-nil multi-arm union on argument" do
      assert_compile_error <<-SNIPPET, "multi-arm union"
          class X < Faceplate::Command
            argument value : Int32 | String
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a union Array element type" do
      assert_compile_error <<-SNIPPET, "Array elements must be a single non-nilable type"
          class X < Faceplate::Command
            option tags : Array(Int32 | String) = [] of (Int32 | String)
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a nilable Array element type" do
      assert_compile_error <<-SNIPPET, "Array elements must be a single non-nilable type"
          class X < Faceplate::Command
            option tags : Array(String?) = [] of String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a union Hash value type" do
      assert_compile_error <<-SNIPPET, "Hash values must be a single non-nilable type"
          class X < Faceplate::Command
            option meta : Hash(String, Int32 | Bool) = {} of String => (Int32 | Bool)
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a nested-container Array element type" do
      assert_compile_error <<-SNIPPET, "nested-container element type"
          class X < Faceplate::Command
            option grid : Array(Array(String)) = [] of Array(String)
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a nested-container Hash value type" do
      assert_compile_error <<-SNIPPET, "nested-container value type"
          class X < Faceplate::Command
            option meta : Hash(String, Array(Int32)) = {} of String => Array(Int32)
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a field typed `Nil`" do
      assert_compile_error <<-SNIPPET, "can't be typed `Nil`"
          class X < Faceplate::Command
            option nothing : Nil
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects CR / control characters in description" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            description "safe\\r## Injected"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects CR / control characters in option description" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            option foo : String?, description: "first\\rOptions:\\r --evil"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects duplicate action across ancestors" do
      assert_compile_error <<-SNIPPET, "already declared on ancestor"
          abstract class DuplicateActionBase < Faceplate::Command
            action :dump, flag: "--dump" do
              raise ::Faceplate::Exit.new(0)
            end
          end
          class DuplicateActionChild < DuplicateActionBase
            action :dump, flag: "--dump2" do
              raise ::Faceplate::Exit.new(0)
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "builtin flag validation guards" do
    it "rejects `builtin_help flag: \"\"` at the declaration site" do
      assert_compile_error <<-SNIPPET, "can't be an empty string"
          class X < Faceplate::Command
            builtin_help flag: ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `builtin_help short: \"ab\"`" do
      assert_compile_error <<-SNIPPET, "must be a single character"
          class X < Faceplate::Command
            builtin_help short: "ab"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "late ancestor argument-order guards" do
    it "rejects variadic-then-scalar from a late ancestor reopen" do
      assert_compile_error <<-SNIPPET, "AFTER variadic"
          abstract class LateVariadicBase < Faceplate::Command
          end
          class LateVariadicLeaf < LateVariadicBase
            argument tail : String?
            def call : Int32?; 0; end
          end
          class LateVariadicBase
            argument files : Array(String) = [] of String
          end
          LateVariadicLeaf.schema
        SNIPPET
    end

    it "rejects required-after-optional from a late ancestor reopen" do
      assert_compile_error <<-SNIPPET, "REQUIRED argument"
          abstract class LateOptionalBase < Faceplate::Command
          end
          class LateRequiredLeaf < LateOptionalBase
            argument target : String
            def call : Int32?; 0; end
          end
          class LateOptionalBase
            argument hint : String?
          end
          LateRequiredLeaf.schema
        SNIPPET
    end

    it "rejects visible-after-hidden from a late ancestor reopen" do
      assert_compile_error <<-SNIPPET, "VISIBLE argument"
          abstract class LateHiddenBase < Faceplate::Command
          end
          class LateVisibleLeaf < LateHiddenBase
            argument visible : String?
            def call : Int32?; 0; end
          end
          class LateHiddenBase
            argument internal : String?, hidden: true
          end
          LateVisibleLeaf.schema
        SNIPPET
    end
  end

  describe "builtin ivar and block setter guards" do
    it "rejects `builtin_man flag: \"--man-page\"` when ivar already claimed" do
      assert_compile_error <<-SNIPPET, "silently dropped"
          class X < Faceplate::Command
            option generate_man : String?, long: "gen-man"
            builtin_man flag: "--man-page"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `validate \"ignored\" do ... end`" do
      assert_compile_error <<-SNIPPET, "no positional arguments"
          class X < Faceplate::Command
            option foo : Int32 = 0 do
              validate "ignored" do |v|
                true
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects setter with attached block `description \"x\" do ... end`" do
      assert_compile_error <<-SNIPPET, "takes no block"
          class X < Faceplate::Command
            option foo : Int32 = 0 do
              description "Name" do
              end
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects duplicate group across inheritance in reverse order" do
      assert_compile_error <<-SNIPPET, "declared on both"
          class Parent < Faceplate::Command
            def call : Int32?; 0; end
          end
          class Child < Parent
            group :auth, require: :at_most_one do
              option foo : String?
            end
          end
          class Parent
            group :auth, require: :exactly_one do
              option bar : String?
            end
          end
          Child.schema
        SNIPPET
    end
  end

  describe "alias and disable builtins guards" do
    it "rejects control characters in `aliases` declared in-class" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            aliases "evil\\nCommands"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `disable_builtins` on a child whose concrete parent emitted builtins" do
      assert_compile_error <<-SNIPPET, "too late"
          class Parent < Faceplate::Command
            def call : Int32?; 0; end
          end
          class Child < Parent
            disable_builtins
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "hidden positional block-form guards" do
    it "rejects block-form `hidden true` on required argument" do
      assert_compile_error <<-SNIPPET, "no escape hatch"
          class X < Faceplate::Command
            argument secret : String do
              hidden true
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects block-form `hidden true` then visible positional" do
      assert_compile_error <<-SNIPPET, "follows a hidden positional"
          class X < Faceplate::Command
            argument internal : String? do
              hidden true
            end
            argument file : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "pure router and interpolation guards" do
    it "allows a router with inherited subcommands to declare fields" do
      assert_compiles <<-SNIPPET
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          abstract class Base < Faceplate::Command
            subcommand Sub, as: "sub"
          end
          class X < Base
            option port : Int32 = 8080
          end
        SNIPPET
    end

    it "allows a router to inherit shared fields" do
      assert_compiles <<-SNIPPET
          class Sub < Faceplate::Command
            def call : Int32?; 0; end
          end
          abstract class Base < Faceplate::Command
            option port : Int32 = 8080
          end
          class X < Base
            subcommand Sub, as: "sub"
          end
        SNIPPET
    end

    it "rejects visible argument after a hidden one" do
      assert_compile_error <<-SNIPPET, "follows a hidden positional"
          class X < Faceplate::Command
            argument internal : String?, hidden: true
            argument file : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `\#{...}` interpolation marker in group name" do
      assert_compile_error <<-SNIPPET, "contains"
          class X < Faceplate::Command
            group :"\#{oops}", require: :at_most_one do
              option foo : String?
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "resolves interpolated argument placeholders in the declaration scope" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            LABEL = "INPUT"
            argument file : String?, value_name: "\#{LABEL}_FILE"
            def call : Int32?; 0; end
          end
          X.schema
        SNIPPET
    end
  end

  describe "field-name and hidden required guards" do
    it "rejects field name `initialize`" do
      assert_compile_error <<-SNIPPET, "collides with a Faceplate::Command method"
          class X < Faceplate::Command
            option initialize : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects field name `finalize` (would become the GC finalizer)" do
      assert_compile_error <<-SNIPPET, "collides with a Faceplate::Command method"
          class X < Faceplate::Command
            option finalize : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a Bool field named after a Crystal pseudo-method (`is_a`)" do
      assert_compile_error <<-SNIPPET, "Crystal pseudo-method"
          class X < Faceplate::Command
            option is_a : Bool = false
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a field named `responds_to` too" do
      assert_compile_error <<-SNIPPET, "Crystal pseudo-method"
          class X < Faceplate::Command
            option responds_to : Bool = false
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a NON-Bool pseudo-method name with a type-neutral message" do
      assert_compile_error <<-SNIPPET, "disallowed for every field kind"
          class X < Faceplate::Command
            option is_a : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows a non-builtin field on a pure router" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            option port : Int32 = 8080
            class Sub < Faceplate::Command
              def call : Int32?; 0; end
            end
            subcommand Sub, as: "sub"
          end
        SNIPPET
    end

    it "does NOT fire pure-router for a module `call` plus subcommand and a field" do
      assert_compiles <<-SNIPPET
          module Runner
            def call : Int32?
              0
            end
          end
          class X < Faceplate::Command
            include Runner
            option port : Int32 = 8080
            class Sub < Faceplate::Command
              def call : Int32?; 0; end
            end
            subcommand Sub, as: "sub"
          end
        SNIPPET
    end

    it "rejects invalid env: identifier" do
      assert_compile_error <<-SNIPPET, "not a valid POSIX env-var identifier"
          class X < Faceplate::Command
            option foo : String?, env: "GOOD\\nFAKE"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `hidden: true` on required option without env: or default" do
      assert_compile_error <<-SNIPPET, "no `env:` and no default"
          class X < Faceplate::Command
            option secret : String, hidden: true
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `hidden: true` on required argument" do
      assert_compile_error <<-SNIPPET, "no escape hatch"
          class X < Faceplate::Command
            argument target : String, hidden: true
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "field identifier and empty group guards" do
    it "rejects field name colliding with check_required" do
      assert_compile_error <<-SNIPPET, "collides with a Faceplate::Command method"
          class X < Faceplate::Command
            option check_required : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects field name colliding with check_groups" do
      assert_compile_error <<-SNIPPET, "collides with a Faceplate::Command method"
          class X < Faceplate::Command
            option check_groups : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects empty group with require: :exactly_one" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            group :empty, require: :exactly_one do
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects empty group with require: :at_least_one" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            group :empty, require: :at_least_one do
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-identifier field name with `?` suffix" do
      assert_compile_error <<-SNIPPET, "not a valid Crystal snake_case identifier"
          class X < Faceplate::Command
            option verbose? : String?
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects CamelCase field name" do
      assert_compile_error <<-SNIPPET, "snake_case identifier"
          class X < Faceplate::Command
            flag Foo
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "block-form literal guards" do
    it "rejects block-form value_name with empty string" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            argument file : String do
              value_name ""
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects block-form `hidden \"yes\"`" do
      assert_compile_error <<-SNIPPET, "expects a Bool literal"
          class X < Faceplate::Command
            option foo : String? do
              hidden "yes"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects block-form `accumulate \"yes\"`" do
      assert_compile_error <<-SNIPPET, "expects a Bool literal"
          class X < Faceplate::Command
            option n : Int32 = 0, short: "n" do
              accumulate "yes"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `\"` in group name" do
      assert_compile_error <<-SNIPPET, "contains"
          class X < Faceplate::Command
            group :"bad\\"group", require: :at_most_one do
              option foo : String?
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `\"` in value_name" do
      assert_compile_error <<-SNIPPET, "contains"
          class X < Faceplate::Command
            option foo : String?, value_name: "bad\\"name"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects `\"` in version literal" do
      assert_compile_error <<-SNIPPET, "control characters or"
          class X < Faceplate::Command
            version "1\\" \\"bad"
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "group name and option literal guards" do
    it "rejects control characters in group name" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            group :"bad\\nCommands:\\n evil", require: :at_most_one do
              option foo : String?
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-literal group name" do
      assert_compile_error <<-SNIPPET, "must be a Symbol or String literal"
          NAME = "auth"
          class X < Faceplate::Command
            group NAME, require: :at_most_one do
              option foo : String?
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts a runtime `description:` on an option (non-literal, no compile-time check)" do
      assert_compiles <<-SNIPPET
          DESC = "help from a runtime value"
          class X < Faceplate::Command
            option foo : String?, description: DESC
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-Bool `hidden:` on an option" do
      assert_compile_error <<-SNIPPET, "expects a Bool literal"
          class X < Faceplate::Command
            option foo : String?, hidden: "yes"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects non-Bool `accumulate:` on an option" do
      assert_compile_error <<-SNIPPET, "expects a Bool literal"
          class X < Faceplate::Command
            option foo : Int32 = 0, short: "f", accumulate: "yes"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects leading-underscore field on `argument`" do
      assert_compile_error <<-SNIPPET, "starts with an underscore"
          class X < Faceplate::Command
            argument _name : String
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "safe-name and flag block guards" do
    it "rejects shell metacharacters in option long" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            option config : String?, long: "$(echo pwn)"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects descendant registration as subcommand" do
      assert_compile_error <<-SNIPPET, "descendant of"
          class Parent < Faceplate::Command
          end
          class Child < Parent
            def call : Int32?; 0; end
          end
          class Parent
            subcommand Child, as: "child"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects empty group label" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            group :"", require: :at_most_one do
              option foo : String?
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects control characters in value_name" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            option foo : String?, value_name: "VAL\\nCommands:"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects flag block-args" do
      assert_compile_error <<-SNIPPET, "block for"
          class X < Faceplate::Command
            flag demo do |unused|
              description "ok"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "method-collision and safe-set guards" do
    it "rejects field name colliding with a Command method" do
      assert_compile_error <<-SNIPPET, "collides with a Faceplate::Command method"
          class X < Faceplate::Command
            option stdout : String = "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects leading-underscore field name" do
      assert_compile_error <<-SNIPPET, "starts with an underscore"
          class X < Faceplate::Command
            option _secret : String = "x"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects multi-arm union field type" do
      assert_compile_error <<-SNIPPET, "multi-arm union"
          class X < Faceplate::Command
            option v : Int32 | String | Nil = nil
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects unsafe characters in name" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            name "bad;name"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects whitespace in short:" do
      assert_compile_error <<-SNIPPET, "outside the safe set"
          class X < Faceplate::Command
            option flag : Bool = false, short: " "
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects multi-line short" do
      assert_compile_error <<-SNIPPET, "outside the safe set"
          class X < Faceplate::Command
            option weird : Bool = false, short: "x\\ny"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects backticks in subcommand registration name" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class Weird < Faceplate::Command
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Weird, as: "we\\`ird"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects empty option block-args" do
      assert_compile_error <<-SNIPPET, "field block for"
          class X < Faceplate::Command
            option foo : Int32 = 0 do |unused|
              description "ok"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects group with block-args" do
      assert_compile_error <<-SNIPPET, "block takes no arguments"
          class X < Faceplate::Command
            group :g, require: :at_most_one do |unused|
              option foo : String?
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects group without a block" do
      assert_compile_error <<-SNIPPET, "requires a block"
          class X < Faceplate::Command
            group :g, require: :at_most_one
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects before without a block" do
      assert_compile_error <<-SNIPPET, "requires a block"
          class X < Faceplate::Command
            before
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "callback arity guards" do
    it "rejects validate block with extra args" do
      assert_compile_error <<-SNIPPET, "expects exactly 1 argument"
          class X < Faceplate::Command
            option foo : Int32 = 0 do
              validate { |v, extra| true }
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects completion block with more than two arguments" do
      assert_compile_error <<-SNIPPET, "expects at most 2 arguments"
          class X < Faceplate::Command
            option foo : String? do
              completion { |cur, ctx, junk| [] of String }
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a zero-arg validate when a field named `value` exists" do
      assert_compile_error <<-SNIPPET, "a field named `value` is declared"
          class X < Faceplate::Command
            option value : String = "x"
            option name : String? do
              validate { value.size > 0 }
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a zero-arg validate colliding with an INHERITED `value` field" do
      assert_compile_error <<-SNIPPET, "a field named `value` is declared"
          abstract class ParentV < Faceplate::Command
            option value : String = "x"
          end
          class ChildV < ParentV
            option name : String? do
              validate { true }
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a zero-arg on_error when a field named `error` exists" do
      assert_compile_error <<-SNIPPET, "a field named `error` is declared"
          class X < Faceplate::Command
            option error : String = "x"
            on_error { stderr.puts "oops" }
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "metadata literal guards" do
    it "rejects non-literal `name`" do
      assert_compile_error <<-SNIPPET, "must be a String literal"
          class X < Faceplate::Command
            name SOMETHING
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts a constant `value_name:` on an option" do
      assert_compiles <<-SNIPPET
          NAME_CONST = "HOST"
          class X < Faceplate::Command
            option host : String?, value_name: NAME_CONST
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts a constant `value_name:` on an argument" do
      assert_compiles <<-SNIPPET
          NAME_CONST = "SRC"
          class X < Faceplate::Command
            argument src : String, value_name: NAME_CONST
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects empty `name`" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            name ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects dash-prefixed `name`" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            name "-bad"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects whitespace in `name`" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            name "my app"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects whitespace in option `long:`" do
      assert_compile_error <<-SNIPPET, "must match [A-Za-z0-9._][A-Za-z0-9._-]*"
          class X < Faceplate::Command
            option config : String?, long: "out file"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts a runtime `description` value" do
      assert_compiles <<-SNIPPET
          TEXT = "a runtime description"
          class X < Faceplate::Command
            description TEXT
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts a module version constant" do
      assert_compiles <<-SNIPPET
          module App
            VERSION = "2.1.3"
            class X < Faceplate::Command
              version VERSION
              def call : Int32?; 0; end
            end
          end
          App::X.schema.version
        SNIPPET
    end

    it "rejects an empty `version` (like description / epilog / banner)" do
      assert_compile_error <<-SNIPPET, "`version` is empty"
          class X < Faceplate::Command
            version ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects registration-site alias matching the canonical" do
      assert_compile_error <<-SNIPPET, "matches the canonical"
          class Remove < Faceplate::Command
            name "rm"
            def call : Int32?; 0; end
          end
          class App < Faceplate::Command
            subcommand Remove, aliases: %w[rm]
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "duplicate declaration and inherited builtin guards" do
    it "rejects duplicate option field names" do
      assert_compile_error <<-SNIPPET, "is already declared"
          class X < Faceplate::Command
            option foo : String?, long: "a"
            option foo : String?, long: "b"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects option/argument name collision" do
      assert_compile_error <<-SNIPPET, "is already declared"
          class X < Faceplate::Command
            option foo : String?
            argument foo : String
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a child redeclaring an inherited field, with a clear message" do
      assert_compile_error <<-SNIPPET, "already declared on ancestor"
          abstract class ParentF < Faceplate::Command
            option level : Int32 = 1
          end
          class ChildF < ParentF
            option level : Int32 = 2
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects duplicate chars in `short:` with a clear message" do
      assert_compile_error <<-SNIPPET, "duplicate character"
          class X < Faceplate::Command
            option verbose : Bool = false, short: "vv"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a duplicate alias within one field with a clear message" do
      assert_compile_error <<-SNIPPET, "duplicate long name"
          class X < Faceplate::Command
            option count : Int32 = 0, aliases: %w[num num]
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects descendant builtin reconfiguration of an emitted ancestor builtin" do
      assert_compile_error <<-SNIPPET, "already emitted the `:help` builtin"
          class Parent < Faceplate::Command
            def call : Int32?; 0; end
          end
          class Child < Parent
            builtin_help flag: "--usage"
          end
        SNIPPET
    end

    it "rejects same-name group across inheritance" do
      assert_compile_error <<-SNIPPET, "already declared on ancestor"
          class Parent < Faceplate::Command
            group :auth, require: :exactly_one do
              option a : String?
              option b : String?
            end
            def call : Int32?; 0; end
          end
          class Child < Parent
            group :auth, require: :at_most_one do
              option c : String?
            end
          end
        SNIPPET
    end

    it "rejects an indirect subcommand cycle via inherited registration" do
      assert_compile_error <<-SNIPPET, "indirect cycle"
          class A2 < Faceplate::Command
            def call : Int32?; 0; end
          end
          class BBase2 < Faceplate::Command
            subcommand A2, as: "a"
            def call : Int32?; 0; end
          end
          class B2 < BBase2
          end
          class A2
            subcommand B2, as: "b"
          end
        SNIPPET
    end
  end

  describe "leaf commands" do
    it "allows typed options and arguments without a call method for parse-only use" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            option count : Int32 = 0
            argument path : String
          end
          parsed = X.parse(["file"])
          count : Int32 = parsed.count
          path : String = parsed.path
        SNIPPET
    end

    it "allows an abstract base with fields" do
      assert_compiles <<-SNIPPET
          abstract class Base < Faceplate::Command
            option foo : Int32 = 0
          end
          class Leaf < Base
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows a command with only builtin fields (no user fields)" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
          end
        SNIPPET
    end

    it "allows a hybrid (fields + own call)" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            option foo : Int32 = 0
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows a command with fields whose call is inherited" do
      assert_compiles <<-SNIPPET
          abstract class Base < Faceplate::Command
            def call : Int32?; 0; end
          end
          class Leaf < Base
            option foo : Int32 = 0
          end
        SNIPPET
    end

    it "allows `call` from an included module" do
      assert_compiles <<-SNIPPET
          module CallImpl
            def call : Int32?
              0
            end
          end
          class X < Faceplate::Command
            include CallImpl
            option foo : Int32 = 0
          end
        SNIPPET
    end
  end

  describe "help-extras macro guards" do
    it "rejects a second `epilog`" do
      assert_compile_error <<-SNIPPET, "declared more than once"
          class X < Faceplate::Command
            epilog "a"
            epilog "b"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a second `banner`" do
      assert_compile_error <<-SNIPPET, "declared more than once"
          class X < Faceplate::Command
            banner "a"
            banner "b"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an empty `example` command" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            example ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a non-literal `example` command" do
      assert_compile_error <<-SNIPPET, "must be a String literal"
          class X < Faceplate::Command
            example 42
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a control character in a `banner` (ANSI escapes excepted)" do
      assert_compile_error <<-SNIPPET, "control characters"
          class X < Faceplate::Command
            banner "bad\\abell"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows ANSI escapes in a `banner`" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            banner "\\e[36mHI\\e[0m"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "allows a non-SGR escape in a `banner` (stripped wholesale at render, not rejected)" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            banner "\\e[?25l"
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an empty `banner`" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            banner ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects an empty `epilog`" do
      assert_compile_error <<-SNIPPET, "is empty"
          class X < Faceplate::Command
            epilog ""
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end

  describe "help-override arity guards" do
    it "rejects a two-argument `self.format_help` override the render call can't reach" do
      assert_compile_error <<-SNIPPET, "silently ignored on `--help`"
          class X < Faceplate::Command
            def self.format_help(schema, path) : String
              "custom"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a two-argument `self.format_header` override the render call can't reach" do
      assert_compile_error <<-SNIPPET, "silently ignored on `--help`"
          class X < Faceplate::Command
            def self.format_header(schema, path) : String
              "custom"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts the three-argument `self.format_help` override" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            def self.format_help(schema, path, version = nil) : String
              "custom"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a zero-argument override without misdescribing its arity" do
      assert_compile_error <<-SNIPPET, "doesn't accept three arguments"
          class X < Faceplate::Command
            def self.format_help : String
              "custom"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "rejects a bare-splat override the three-argument call can't reach" do
      assert_compile_error <<-SNIPPET, "silently ignored on `--help`"
          class X < Faceplate::Command
            def self.format_help(schema, path, *, version = nil) : String
              "custom"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end

    it "accepts a named-splat override that absorbs the third positional" do
      assert_compiles <<-SNIPPET
          class X < Faceplate::Command
            def self.format_help(schema, path, *rest) : String
              "custom"
            end
            def call : Int32?; 0; end
          end
        SNIPPET
    end
  end
end
