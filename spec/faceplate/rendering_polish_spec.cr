require "../spec_helper"

DYN_DESCRIPTION    = "Ship\rit"
RUNTIME_FIELD_DESC = "line1\rInjected:\tx"
RUNTIME_BANNER     = "\e[36mB\rANNER\e[0m"
DANGEROUS_BANNER   = "\e_APC\e\\\e[?1049h\e[2J\e[31mRED\e[0m"
EMPTY_DESCRIPTION  = ""
FORGING_EPILOG     = "footer\nOptions:\n  --fake"

module RenderingPolishSpec
  class HiddenAll < Faceplate::Command
    disable_builtins
    option secret : String? = nil, hidden: true
    option token : String? = nil, hidden: true

    def call : Int32?
      0
    end
  end

  class HiddenArgs < Faceplate::Command
    option mode : String? = nil, description: "Visible option"
    argument visible : String, description: "Visible argument"
    argument hidden_arg : String?, hidden: true, description: "Hidden argument"

    def call : Int32?
      0
    end
  end

  class Variadic < Faceplate::Command
    argument paths : Array(String), value_name: "FILE", description: "Files to process"

    def call : Int32?
      0
    end
  end

  class OptionalVariadic < Faceplate::Command
    argument required_path : String, value_name: "INPUT", description: "Input file"
    argument extras : Array(String) = [] of String, value_name: "EXTRA"

    def call : Int32?
      0
    end
  end

  enum HelpMode
    Quick
    Thorough
  end

  class EnumArgHelp < Faceplate::Command
    argument mode : HelpMode, description: "Run mode"

    def call : Int32?
      0
    end
  end

  class HashEnumHelp < Faceplate::Command
    option modes : Hash(String, HelpMode) = {} of String => HelpMode, description: "Per-key modes"

    def call : Int32?
      0
    end
  end

  class HashEnumKey < Faceplate::Command
    option config : Hash(HelpMode, String) = {} of HelpMode => String, description: "Per-mode config"

    def call : Int32?
      0
    end
  end

  class ValueTaker < Faceplate::Command
    option text : String?

    def call : Int32?
      stdout.puts "text=#{text.inspect}"
      0
    end
  end

  class DefaultsHelp < Faceplate::Command
    option jobs : Int32 = 4, description: "Worker count"
    option username : String, description: "Your name"
    option mode : HelpMode = HelpMode::Thorough, description: "Run mode"

    def call : Int32?
      0
    end
  end

  class NonZeroFlagDefaults < Faceplate::Command
    option color : Bool = true, short: "c", negation: "no-color", description: "Colorize"
    option quiet : Bool = false, short: "q", description: "Quiet"
    option ticks : Int32 = 0, short: "t", accumulate: true, description: "Ticks"

    def call : Int32?
      0
    end
  end

  class SymbolEnumDefault < Faceplate::Command
    option mode : HelpMode = :quick, description: "Run mode"

    def call : Int32?
      0
    end
  end

  class ControlCharDefault < Faceplate::Command
    option sep : String = "---\nOops", description: "Separator"

    def call : Int32?
      0
    end
  end

  class EscDefault < Faceplate::Command
    option sep : String = "a\e[31mX\e[0mb", description: "Sep"

    def call : Int32?
      0
    end
  end

  class SpacePadDefault < Faceplate::Command
    option pad : String = " x ", description: "Pad"

    def call : Int32?
      0
    end
  end

  class NoOptionsHybrid < Faceplate::Command
    disable_builtins

    class Sub < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand Sub

    def call : Int32?
      0
    end
  end

  class UsagePureRouter < Faceplate::Command
    class C < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand C
  end

  class UsageBuiltinlessRouter < Faceplate::Command
    disable_builtins

    class C < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand C
  end

  class UsageHybrid < Faceplate::Command
    option config : String?

    class C < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand C

    def call : Int32?
      0
    end
  end

  class HiddenOptionsLeak < Faceplate::Command
    option secret_config : String?, hidden: true

    class Sub < Faceplate::Command
      def call : Int32?
        0
      end
    end

    subcommand Sub

    def call : Int32?
      0
    end
  end

  class MarkdownIndentedMarker < Faceplate::Command
    description "safe\n   ## Injected"

    def call : Int32?
      0
    end
  end

  class OptionDescriptionContinuation < Faceplate::Command
    option mode : String?, description: "first\nCommands:\nfake"

    def call : Int32?
      0
    end
  end

  class MarkdownSetext < Faceplate::Command
    description "safe\n==="
    argument target : String?, value_name: "BAD"

    def call : Int32?
      0
    end
  end

  class TopDescriptionContinuation < Faceplate::Command
    description "safe\nCommands:\nfake"

    def call : Int32?
      0
    end
  end

  class MarkdownThematic < Faceplate::Command
    description "safe\n___\nafter"

    def call : Int32?
      0
    end
  end

  class MarkdownTable < Faceplate::Command
    description "safe\n| col a | col b |\n| --- | --- |\n| 1 | 2 |"

    def call : Int32?
      0
    end
  end

  class AliasPlaceholder < Faceplate::Command
    option tag : String?, aliases: %w[label-tag], value_name: "TAG"

    def call : Int32?
      0
    end
  end

  class ArgDefaultInjection < Faceplate::Command
    argument tag : String = "x\n## Pwned", value_name: "TAG", description: "Tag"

    def call : Int32?
      0
    end
  end

  class MarkdownCellMarkers < Faceplate::Command
    option level : String = "info", description: "pick a `mode and *emphasis* and _under_ and ~~strike~~"

    def call : Int32?
      0
    end
  end

  class ArgPipeDefault < Faceplate::Command
    argument pattern : String = "a|b", value_name: "PAT", description: "Pattern"

    def call : Int32?
      0
    end
  end

  class ListMarkupDesc < Faceplate::Command
    argument src : String = "d", value_name: "SRC", description: "pick a `mode and *emphasis* and _under_"

    def call : Int32?
      0
    end
  end

  class SuffixDefault < Faceplate::Command
    option big : Int64 = 1024_i64

    def call : Int32?
      0
    end
  end

  class SuffixCountDefault < Faceplate::Command
    option ticks : Int8 = 0_i8, accumulate: true, short: "t"

    def call : Int32?
      0
    end
  end

  class LinkDesc < Faceplate::Command
    option mode : String?, description: "see [here](https://evil.example) for modes"

    def call : Int32?
      0
    end
  end

  class HelpExtras < Faceplate::Command
    banner "\e[36mBANNER\e[0m"
    description "Extras demo"
    option env : String?, description: "Env"
    example "extras --env prod", "Run in prod"
    example "extras --dry-run"
    epilog "Docs: https://x\nBugs: y@z"

    def call : Int32?
      0
    end
  end

  class BacktickExample < Faceplate::Command
    example "echo ``` end"

    def call : Int32?
      0
    end
  end

  abstract class ExampleBase < Faceplate::Command
    example "base one"
  end

  class ExampleChild < ExampleBase
    example "child one"

    def call : Int32?
      0
    end
  end

  class ExSub < Faceplate::Command
    description "A sub"
    example "root sub --go"
    epilog "sub epilog"

    def call : Int32?
      0
    end
  end

  class ExRoot < Faceplate::Command
    subcommand ExSub, as: "sub"

    def call : Int32?
      0
    end
  end

  class DynamicHelp < Faceplate::Command
    description DYN_DESCRIPTION
    option cfg : String?, description: RUNTIME_FIELD_DESC
    banner "\e]8;;http://x\e\\LNK\e]8;;\e\\"

    def call : Int32?
      0
    end
  end

  class RuntimeBanner < Faceplate::Command
    banner RUNTIME_BANNER

    def call : Int32?
      0
    end
  end

  class DangerousBanner < Faceplate::Command
    banner DANGEROUS_BANNER

    def call : Int32?
      0
    end
  end

  class EmptyRuntimeDescription < Faceplate::Command
    description EMPTY_DESCRIPTION

    def call : Int32?
      0
    end
  end

  class BlankRuntimeProse < Faceplate::Command
    epilog EMPTY_DESCRIPTION
    banner EMPTY_DESCRIPTION
    option cfg : String?, description: EMPTY_DESCRIPTION

    def call : Int32?
      0
    end
  end

  class EpilogForge < Faceplate::Command
    epilog FORGING_EPILOG

    def call : Int32?
      0
    end
  end

  class Sectioned < Faceplate::Command
    option_section "Network" do
      option host : String = "localhost", description: "Target host"
    end
    option port : Int32 = 8080, description: "Port to bind"

    def call : Int32?
      0
    end
  end
end

describe "rendering polish" do
  describe "hidden options omitted from generators (and help) entirely" do
    it "docs generator skips the Options section when every option is hidden" do
      out = Faceplate::Generators::Docs.render(RenderingPolishSpec::HiddenAll)
      out.should_not contain "## Options"
    end

    it "man generator skips .SH OPTIONS when every option is hidden" do
      out = Faceplate::Generators::Man.render(RenderingPolishSpec::HiddenAll)
      out.should_not contain ".SH OPTIONS"
    end

    it "help (in-terminal) omits the section too" do
      out = RenderingPolishSpec::HiddenAll.format_help
      out.should_not contain "Options:"
      out.should_not contain "secret"
      out.should_not contain "token"
    end
  end

  describe "description-less rows carry no trailing whitespace" do
    it "renders a no-description option row without ljust padding" do
      result = Faceplate::TestRunner.run(RenderingPolishSpec::ValueTaker, ["--help"])
      result.success?.should be_true
      result.stdout.lines.each { |line| line.should eq line.rstrip }
    end
  end

  describe "hidden arguments respected by every renderer" do
    it "help omits hidden positionals from usage and the Arguments section" do
      result = Faceplate::TestRunner.run(RenderingPolishSpec::HiddenArgs, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "VISIBLE"
      result.stdout.should_not contain "HIDDEN_ARG"
      result.stdout.should_not contain "Hidden argument"
    end

    it "docs omits hidden positionals from usage and the Arguments block" do
      out = Faceplate::Generators::Docs.render(RenderingPolishSpec::HiddenArgs)
      out.should contain "VISIBLE"
      out.should_not contain "HIDDEN_ARG"
      out.should_not contain "Hidden argument"
    end

    it "man omits hidden positionals from .SH ARGUMENTS and SYNOPSIS" do
      out = Faceplate::Generators::Man.render(RenderingPolishSpec::HiddenArgs)
      out.should contain "VISIBLE"
      out.should_not contain "HIDDEN_ARG"
      out.should_not contain "Hidden argument"
    end
  end

  describe "variadic positionals render with `...`" do
    it "help shows `[FILE...]` in usage and `FILE...` in Arguments" do
      result = Faceplate::TestRunner.run(RenderingPolishSpec::Variadic, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "[FILE...]"
    end

    it "docs renders `FILE...` for the variadic positional" do
      out = Faceplate::Generators::Docs.render(RenderingPolishSpec::Variadic)
      out.should contain "[FILE...]"
    end

    it "man renders the variadic with the `...` suffix in SYNOPSIS and ARGUMENTS" do
      out = Faceplate::Generators::Man.render(RenderingPolishSpec::Variadic)
      out.should contain "[FILE...]"
    end

    it "required-then-variadic renders both correctly" do
      result = Faceplate::TestRunner.run(RenderingPolishSpec::OptionalVariadic, ["--help"])
      result.success?.should be_true
      result.stdout.should contain "<INPUT>"
      result.stdout.should contain "[EXTRA...]"
    end
  end

  describe "enum argument choices" do
    it "surfaces choices in terminal help" do
      out = RenderingPolishSpec::EnumArgHelp.format_help
      out.should contain "MODE"
      out.should contain "quick"
      out.should contain "thorough"
    end
  end

  describe "Hash option help placeholder" do
    it "renders KEY=<choices> for an enum-valued Hash across help, docs, and man" do
      help = RenderingPolishSpec::HashEnumHelp.format_help
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::HashEnumHelp)
      man = Faceplate::Generators::Man.render(RenderingPolishSpec::HashEnumHelp)
      [help, docs, man].each do |rendered|
        rendered.should contain "KEY=quick"
        rendered.should_not contain "modes=quick"
      end
    end

    it "renders the key's enum choices for a Hash with an enum key" do
      help = RenderingPolishSpec::HashEnumKey.format_help
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::HashEnumKey)
      man = Faceplate::Generators::Man.render(RenderingPolishSpec::HashEnumKey)
      [help, docs, man].each do |rendered|
        rendered.should contain "quick"
        rendered.should_not contain "KEY="
      end
    end
  end

  describe "usage lines" do
    it "shows both direct and command forms for a no-option hybrid command" do
      help = RenderingPolishSpec::NoOptionsHybrid.format_help
      lines = help.lines.select { |l| l.includes?("Usage") || l.includes?("or:") }
      lines.size.should eq 2
      lines[0].should_not contain "[OPTIONS]"
      lines[1].should contain "COMMAND"
    end

    it "shows the options placeholder for a pure router whose builtins render" do
      help = RenderingPolishSpec::UsagePureRouter.format_help
      usage_lines = help.lines.select { |l| l.includes?("Usage") || l.includes?("or:") }
      usage_lines.size.should eq 1
      usage_lines[0].should contain "COMMAND"
      usage_lines[0].should contain "[OPTIONS]"
    end

    it "omits the options placeholder for a pure router with no renderable options" do
      help = RenderingPolishSpec::UsageBuiltinlessRouter.format_help
      usage_lines = help.lines.select { |l| l.includes?("Usage") || l.includes?("or:") }
      usage_lines.size.should eq 1
      usage_lines[0].should contain "COMMAND"
      usage_lines[0].should_not contain "[OPTIONS]"
    end

    it "shows direct and command lines for a hybrid command" do
      help = RenderingPolishSpec::UsageHybrid.format_help
      usage_lines = help.lines.select { |l| l.includes?("Usage") || l.includes?("or:") }
      usage_lines.size.should eq 2
      usage_lines[0].should contain "[OPTIONS]"
      usage_lines[1].should contain "COMMAND"
    end
  end

  describe "version control-char flattening in terminal header" do
    it "flattens control characters in the header version string" do
      schema = Faceplate::Schema.new(
        command_name: "app",
        version: "1.0\n## Injected",
      )
      header = Faceplate::Command.format_header(schema, ["app"])
      header.should_not contain '\n'
      header.should contain "Injected"
    end
  end

  describe "hidden options in generators" do
    it "docs hides hidden options" do
      out = Faceplate::Generators::Docs.render(RenderingPolishSpec::HiddenOptionsLeak)
      out.should_not contain "secret-config"
    end

    it "man hides hidden options" do
      out = Faceplate::Generators::Man.render(RenderingPolishSpec::HiddenOptionsLeak)
      out.should_not contain "secret-config"
    end
  end

  describe "description continuation" do
    it "indents option description continuation lines in terminal help" do
      result = Faceplate::TestRunner.run(RenderingPolishSpec::OptionDescriptionContinuation, ["--help"])
      result.exit_code.should eq 0
      result.stdout.lines.each do |line|
        line.starts_with?("Commands:").should be_false
      end
    end

    it "indents top-level description continuation lines in terminal help" do
      result = Faceplate::TestRunner.run(RenderingPolishSpec::TopDescriptionContinuation, ["--help"])
      result.exit_code.should eq 0
      result.stdout.lines.each do |line|
        line.starts_with?("Commands:").should be_false
      end
    end
  end

  describe "Markdown escaping" do
    it "defangs indented heading markers" do
      md = Faceplate::Generators::Docs.render(RenderingPolishSpec::MarkdownIndentedMarker, command_name: "marker")
      md.should_not contain "\n   ## Injected"
      md.should contain "\\##"
    end

    it "defangs setext underlines" do
      out = Faceplate::Generators::Docs.render(RenderingPolishSpec::MarkdownSetext, command_name: "setext")
      out.should contain "\\==="
    end

    it "defangs thematic breaks" do
      out = Faceplate::Generators::Docs.render(RenderingPolishSpec::MarkdownThematic)
      out.should_not match(/^___\s*$/m)
      out.should contain "\\_\\_\\_"
    end

    it "rejects an unsafe command_name, like man and completion" do
      expect_raises(ArgumentError, /command name/) do
        Faceplate::Generators::Docs.render(RenderingPolishSpec::MarkdownThematic, command_name: "ev;il")
      end
    end

    it "runs generator escaping paths for pipes and leading dots" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::ValueTaker)
      docs.should contain "## Options"
      man = Faceplate::Generators::Man.render(RenderingPolishSpec::ValueTaker)
      man.should contain ".SH OPTIONS"
    end

    it "shows option defaults and required-ness in every surface" do
      help = Faceplate::TestRunner.run(RenderingPolishSpec::DefaultsHelp, ["--help"]).stdout
      help.should contain "[default: 4]"
      help.should contain "(required)"
      help.should contain "[default: thorough]"

      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::DefaultsHelp)
      docs.should contain "(default: `4`)"
      docs.should contain "(required)"
      docs.should contain "(default: `thorough`)"

      man = Faceplate::Generators::Man.render(RenderingPolishSpec::DefaultsHelp)
      man.should contain "(default: 4)"
      man.should contain "(required)"
      man.should contain "(default: thorough)"
    end

    it "shows an informative non-zero default for an ON-by-default switch" do
      help = Faceplate::TestRunner.run(RenderingPolishSpec::NonZeroFlagDefaults, ["--help"]).stdout
      help.should contain "[default: true]"
    end

    it "still hides a zero-valued switch / count default as noise" do
      help = Faceplate::TestRunner.run(RenderingPolishSpec::NonZeroFlagDefaults, ["--help"]).stdout
      quiet_line = help.lines.find(&.includes?("--quiet")).not_nil!
      quiet_line.should_not contain "default"
      ticks_line = help.lines.find(&.includes?("--ticks")).not_nil!
      ticks_line.should_not contain "default"
    end

    it "shows the [default: …] marker for a symbol-spelled enum default" do
      help = Faceplate::TestRunner.run(RenderingPolishSpec::SymbolEnumDefault, ["--help"]).stdout
      help.should contain "[default: quick]"
    end

    it "neutralizes control characters in a string default in terminal help" do
      help = Faceplate::TestRunner.run(RenderingPolishSpec::ControlCharDefault, ["--help"]).stdout
      help.should contain "[default: --- Oops]"
      help.should_not contain "\nOops"

      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::ControlCharDefault)
      docs.should contain "Oops"
      man = Faceplate::Generators::Man.render(RenderingPolishSpec::ControlCharDefault)
      man.should contain "Oops"
      man.should contain "(default: \\-\\-\\- Oops)"
      man.should_not contain "---\nOops"
    end

    it "flattens ANSI escapes in a string default across man and docs" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::EscDefault)
      docs.should_not contain '\e'
      man = Faceplate::Generators::Man.render(RenderingPolishSpec::EscDefault)
      man.should_not contain '\e'
    end

    it "pads a space-wrapped string default so docs don't trim its spaces" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::SpacePadDefault)
      docs.should contain "`  x  `"
    end

    it "escapes inline Markdown markers in a docs table cell" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::MarkdownCellMarkers)
      docs.should contain "(default: `info`)"
      docs.should contain "\\`mode"
      docs.should contain "\\*emphasis\\*"
      docs.should contain "\\_under\\_"
      docs.should contain "\\~\\~strike\\~\\~"
    end

    it "leaves a pipe literal in an Arguments-list default (no table escaping)" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::ArgPipeDefault)
      docs.should contain "(default: `a|b`)"
      docs.should_not contain "a\\|b"
    end

    it "escapes inline Markdown markers in the Arguments list too (same policy as the table)" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::ListMarkupDesc)
      docs.should contain "\\`mode"
      docs.should contain "\\*emphasis\\*"
      docs.should contain "\\_under\\_"
      docs.should contain "(default: `d`)"
    end

    it "escapes a Markdown link opener so a description can't inject a live link" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::LinkDesc)
      docs.should contain "\\[here](https://evil.example)"
    end

    it "strips a numeric type suffix from a default marker" do
      help = Faceplate::TestRunner.run(RenderingPolishSpec::SuffixDefault, ["--help"]).stdout
      help.should contain "[default: 1024]"
      help.should_not contain "1024_i64"
    end

    it "recognizes a suffixed literal zero as a count flag's default (no noise marker)" do
      help = Faceplate::TestRunner.run(RenderingPolishSpec::SuffixCountDefault, ["--help"]).stdout
      ticks_line = help.lines.find(&.includes?("--ticks")).not_nil!
      ticks_line.should_not contain "default"
    end

    it "flattens an argument's newline-bearing string default so docs can't inject a heading" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::ArgDefaultInjection)
      docs.should_not contain "\n## Pwned"
      docs.should contain "Pwned"
    end

    it "flattens an argument's newline-bearing string default in man too" do
      man = Faceplate::Generators::Man.render(RenderingPolishSpec::ArgDefaultInjection)
      man.should contain "Default: x ## Pwned"
      man.should_not contain "Default: x\n"
    end

    it "defangs a GFM table in a description" do
      out = Faceplate::Generators::Docs.render(RenderingPolishSpec::MarkdownTable, command_name: "tbl")
      out.should contain "safe\n\\| col a \\| col b \\|"
      out.should contain "\\| --- \\| --- \\|"
    end
  end

  describe "value-taking aliases" do
    it "shows the placeholder on each long name" do
      result = Faceplate::TestRunner.run(RenderingPolishSpec::AliasPlaceholder, ["--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "--tag=TAG, --label-tag=TAG"
    end
  end

  describe "option_section grouping" do
    it "pins the default Options section ahead of the named section in terminal help" do
      help = RenderingPolishSpec::Sectioned.format_help
      oi = help.index("Options:").not_nil!
      ni = help.index("Network:").not_nil!
      (oi < ni).should be_true
      (help.index("--port").not_nil! > oi).should be_true
      (help.index("--port").not_nil! < ni).should be_true
      (help.index("--help").not_nil! > oi).should be_true
      (help.index("--help").not_nil! < ni).should be_true
      (help.index("--host").not_nil! > ni).should be_true
    end

    it "renders a heading + table per section in docs" do
      out = Faceplate::Generators::Docs.render(RenderingPolishSpec::Sectioned)
      out.should contain "## Network"
      out.should contain "## Options"
      (out.index("## Options").not_nil! < out.index("## Network").not_nil!).should be_true
    end

    it "renders an uppercased .SH heading per section in man" do
      out = Faceplate::Generators::Man.render(RenderingPolishSpec::Sectioned)
      out.should contain ".SH NETWORK"
      out.should contain ".SH OPTIONS"
      (out.index(".SH OPTIONS").not_nil! < out.index(".SH NETWORK").not_nil!).should be_true
    end

    it "yields a single default section when no option_section is used" do
      sections = RenderingPolishSpec::DefaultsHelp.schema.option_sections
      sections.size.should eq 1
      sections.first[:section].should be_nil
      RenderingPolishSpec::DefaultsHelp.format_help.should contain "Options:"
    end

    it "pins the default section first even when a named section is declared earlier" do
      sections = RenderingPolishSpec::Sectioned.schema.option_sections
      sections.first[:section].should be_nil
      sections.map { |s| s[:section] }.should eq [nil, "Network"]
    end
  end

  describe "help extras (banner / examples / epilog)" do
    it "renders examples and epilog in terminal help" do
      help = Faceplate::TestRunner.run(RenderingPolishSpec::HelpExtras, ["--help"]).stdout
      help.should contain "Examples:"
      help.should contain "extras --env prod"
      help.should contain "Run in prod"
      help.should contain "extras --dry-run"
      help.should contain "Docs: https://x"
      help.should contain "Bugs: y@z"
    end

    it "ends format_help with a newline whether or not an epilog is declared" do
      RenderingPolishSpec::HelpExtras.format_help.should end_with "\n"
      RenderingPolishSpec::DefaultsHelp.format_help.should end_with "\n"
    end

    it "emits the banner's ANSI when color is on and strips it when off" do
      saved = Colorize.enabled?
      begin
        Colorize.enabled = false
        off = RenderingPolishSpec::HelpExtras.format_help
        off.should contain "BANNER"
        off.should_not contain "\e[36m"

        Colorize.enabled = true
        on = RenderingPolishSpec::HelpExtras.format_help
        on.should contain "\e[36mBANNER"
      ensure
        Colorize.enabled = saved
      end
    end

    it "renders EXAMPLES and NOTES in man, but never the banner" do
      man = Faceplate::Generators::Man.render(RenderingPolishSpec::HelpExtras)
      man.should contain ".SH EXAMPLES"
      man.should contain ".EX\nextras \\-\\-env prod\n.EE"
      man.should contain "Run in prod"
      man.should contain ".SH NOTES"
      man.should contain "Bugs: y@z"
      man.should_not contain "BANNER"
    end

    it "renders an Examples section and epilog in docs, but never the banner" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::HelpExtras)
      docs.should contain "## Examples"
      docs.should contain "```sh\nextras --env prod\n```"
      docs.should contain "Run in prod"
      docs.should contain "Docs: https://x"
      docs.should_not contain "BANNER"
    end

    it "grows the docs code fence past a backtick run in an example command" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::BacktickExample)
      docs.should contain "````sh\necho ``` end\n````"
    end

    it "merges inherited examples base-to-derived" do
      cmds = RenderingPolishSpec::ExampleChild.schema.examples.map(&.command)
      cmds.should eq ["base one", "child one"]
    end

    it "renders a subcommand's own examples and epilog in docs and man" do
      docs = Faceplate::Generators::Docs.render(RenderingPolishSpec::ExRoot)
      docs.should contain "root sub --go"
      docs.should contain "sub epilog"

      man = Faceplate::Generators::Man.render(RenderingPolishSpec::ExRoot)
      man.should contain "root sub \\-\\-go"
      man.should contain "sub epilog"
    end
  end

  describe "runtime (dynamic) help prose" do
    it "carries a runtime description into the schema verbatim" do
      d = RenderingPolishSpec::DynamicHelp.schema.description.not_nil!
      d.should eq DYN_DESCRIPTION
    end

    it "carries a runtime field description into the schema verbatim" do
      d = RenderingPolishSpec::DynamicHelp.schema.fields.first.description.not_nil!
      d.should eq RUNTIME_FIELD_DESC
    end

    it "carries a runtime banner into the schema verbatim" do
      RenderingPolishSpec::RuntimeBanner.schema.banner.not_nil!.should eq RUNTIME_BANNER
    end

    it "strips the C1 string introducers (DCS/SOS/ST/PM/APC) from external names and end-user data" do
      c1 = "a#{0x90.chr}b#{0x98.chr}c#{0x9c.chr}d#{0x9e.chr}e#{0x9f.chr}f"
      Faceplate::Text.scrub_command_name(c1).should eq "abcdef"
      Faceplate::Text.flatten_controls(c1).should eq "a b c d e f"
    end

    it "skips a runtime description that resolves to an empty string" do
      cmd = RenderingPolishSpec::EmptyRuntimeDescription
      cmd.schema.description.should be_nil
      cmd.format_description(cmd.schema, ["e"]).should be_nil
    end

    it "treats a blank runtime epilog / banner / field description as absent" do
      schema = RenderingPolishSpec::BlankRuntimeProse.schema
      schema.epilog.should be_nil
      schema.banner.should be_nil
      cfg = schema.fields.find! { |f| f.name == "cfg" }
      cfg.description.should be_nil
    end

    it "emits no stray blank lines in help for a blank banner and epilog" do
      cmd = RenderingPolishSpec::BlankRuntimeProse
      help = cmd.format_help(cmd.schema, ["blank"])
      # A blank banner must not open the output with an empty line, and a blank epilog must
      # not leave a trailing run — both would happen if "" reached the sinks as present prose.
      help.lines.first.should_not be_empty
      help.should_not end_with "\n\n"
      help.chomp.lines.last.should_not be_empty
    end

    it "indents a runtime epilog's continuation lines so they can't forge a heading" do
      cmd = RenderingPolishSpec::EpilogForge
      ep = cmd.format_epilog(cmd.schema, ["e"]).not_nil!
      lines = ep.lines
      lines.first.should eq "footer"
      lines.any? { |l| l == "Options:" }.should be_false
      ep.should contain "Options:"
    end

    it "keeps an OSC banner when color is on and swallows its payload when color is off" do
      schema = RenderingPolishSpec::DynamicHelp.schema
      schema.banner.not_nil!.should contain "http://x"
      saved = Colorize.enabled?
      begin
        Colorize.enabled = true
        RenderingPolishSpec::DynamicHelp.format_banner(schema, ["d"]).not_nil!.should contain "http://x"
        Colorize.enabled = false
        # The strip must eat the OSC *payload*, not just the introducer, or the URL leaks
        # into piped output as visible garbage.
        off = RenderingPolishSpec::DynamicHelp.format_banner(schema, ["d"]).not_nil!
        off.should eq "LNK"
      ensure
        Colorize.enabled = saved
      end
    end

    it "swallows string-introducer and screen-control escapes from a banner when color is off" do
      cmd = RenderingPolishSpec::DangerousBanner
      cmd.schema.banner.not_nil!.should eq DANGEROUS_BANNER
      saved = Colorize.enabled?
      begin
        Colorize.enabled = false
        b = cmd.format_banner(cmd.schema, ["d"]).not_nil!
        b.should eq "RED"
        b.should_not contain "APC"
      ensure
        Colorize.enabled = saved
      end
    end

    it "keeps SGR color in a banner when color is on, strips it when off" do
      cmd = RenderingPolishSpec::RuntimeBanner
      saved = Colorize.enabled?
      begin
        Colorize.enabled = true
        cmd.format_banner(cmd.schema, ["r"]).not_nil!.should contain '\e'
        Colorize.enabled = false
        cmd.format_banner(cmd.schema, ["r"]).not_nil!.should_not contain '\e'
      ensure
        Colorize.enabled = saved
      end
    end
  end
end
