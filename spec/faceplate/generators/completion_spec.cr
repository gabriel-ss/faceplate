require "../../spec_helper"

module CompletionSpec
  class Build < Faceplate::Command
  end

  class App < Faceplate::Command
    builtin_completion
    option port : Int32 = 8080, short: "p", description: "Port"
    flag verbose, short: "v"
    subcommand Build, aliases: %w[b]

    def call : Int32?
      0
    end
  end

  class CollisionA < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class CollisionB < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class CollisionRoot < Faceplate::Command
    subcommand CollisionA
    subcommand CollisionB
  end

  class CollisionB
    name "collision-a"
  end

  abstract class ValidBase < Faceplate::Command
  end

  class ValidLeaf < ValidBase
    def call : Int32?
      0
    end
  end

  class ValidRoot < ValidBase
    subcommand ValidLeaf, as: "leaf"

    def call : Int32?
      0
    end
  end
end

describe Faceplate::Generators::Completion do
  it "emits a bash script that calls back to the binary via `__faceplate_complete --`" do
    out = Faceplate::Generators::Completion.bash("app")
    out.should contain "complete -F _faceplate_app app"
    out.should contain "__faceplate_complete --"
    out.should contain "COMP_LINE"
    out.should contain "COMP_POINT"
    out.should contain "while IFS= read -r"
    out.should contain "COMPREPLY+="
    out.should_not contain "cut -f1"
  end

  it "rebuilds logical words with a quote-aware scanner, not a naive split" do
    out = Faceplate::Generators::Completion.bash("app")
    out.should_not contain "read -ra"
    out.should contain %(case "$_ch" in)
    out.should contain "lopenq"
    out.should contain "lbreak"
    out.should contain "lfresh"
    out.should contain %(cur="${lcur:lbreak}")
  end

  it "escapes inserted candidates and honors COMP_WORDBREAKS in bash" do
    out = Faceplate::Generators::Completion.bash("app")
    out.should contain "printf -v tail '%q'"
    out.should_not contain "$(printf '%q'"
    out.should contain %(if [[ -n "$lopenq" ]]; then)
    out.should contain "COMP_WORDBREAKS"
    out.should_not contain %(${lcur##*[=:]})
    out.should contain %([ -z "$cand" ] && continue)
  end

  it "emits a zsh script with #compdef header and dual-mode autoload/source footer" do
    out = Faceplate::Generators::Completion.zsh("app")
    out.should contain "#compdef app"
    out.should contain "_app() {"
    out.should contain "__faceplate_complete --"
    out.should contain "_describe"
    out.should contain "if [ \"$funcstack[1]\" = \"_app\" ]; then"
    out.should contain "  _app \"$@\""
    out.should contain "compdef _app app"
    out.should contain "${name//\\\\/\\\\\\\\}"
    out.should contain "${name//:/\\\\:}"
  end

  it "the zsh wrapper forwards `${(Q@)words[2,$CURRENT]}` so the cursor position and quoting are respected" do
    out = Faceplate::Generators::Completion.zsh("app")
    out.should contain "${(Q@)words[2,$CURRENT]}"
    out.should_not contain "${(@)words[2,$CURRENT]}"
    out.should_not contain "${(@)words[2,-1]}"
  end

  it "emits a fish script that registers a callback function" do
    out = Faceplate::Generators::Completion.fish("app")
    out.should contain "function __faceplate_complete_app"
    out.should contain "commandline -xpc"
    out.should contain "commandline -ct"
    out.should_not contain "commandline -opc"
    out.should_not contain "--tokenize"
    out.should contain "$tokens[1] __faceplate_complete --"
    out.should_not contain "app __faceplate_complete --"
    out.should contain "complete -c app -f -a '(__faceplate_complete_app)'"
  end

  it "emits a valid fish script for a name that is a fish reserved word" do
    out = Faceplate::Generators::Completion.fish("set")
    out.should contain "function __faceplate_complete_set"
    out.should contain "$tokens[1] __faceplate_complete --"
    out.should contain "complete -c set -f -a '(__faceplate_complete_set)'"
  end

  it "raises on an unknown shell" do
    expect_raises(Faceplate::ParseError, /unsupported shell/) do
      Faceplate::Generators::Completion.generate("csh", CompletionSpec::App)
    end
  end

  it "is reachable via --generate-completion bash through Runtime" do
    result = Faceplate::TestRunner.run(CompletionSpec::App, ["--generate-completion", "bash"])
    result.exit_code.should eq 0
    result.stdout.should contain "complete -F"
  end

  it "Runtime __complete intercept emits option names for `--<TAB>`" do
    result = Faceplate::TestRunner.run(CompletionSpec::App, ["__faceplate_complete", "--", "--"])
    result.exit_code.should eq 0
    result.stdout.should contain "--port"
    result.stdout.should contain "--verbose"
    result.stdout.should contain "--help"
  end

  it "Runtime __complete intercept emits subcommand names at root with empty cursor" do
    result = Faceplate::TestRunner.run(CompletionSpec::App, ["__faceplate_complete", "--", ""])
    result.exit_code.should eq 0
    result.stdout.should contain "build"
    result.stdout.should contain "b"
  end

  describe "command-name validation" do
    it "rejects semicolons in bash command names" do
      expect_raises(ArgumentError, /command name/) do
        Faceplate::Generators::Completion.bash("app; touch /tmp/pwned")
      end
    end

    it "rejects backticks in zsh command names" do
      expect_raises(ArgumentError, /command name/) do
        Faceplate::Generators::Completion.zsh("app`whoami`")
      end
    end

    it "rejects dollar signs in fish command names" do
      expect_raises(ArgumentError, /command name/) do
        Faceplate::Generators::Completion.fish("app$X")
      end
    end

    it "rejects spaces" do
      expect_raises(ArgumentError, /command name/) do
        Faceplate::Generators::Completion.bash("my app")
      end
    end

    it "rejects empty command names" do
      expect_raises(ArgumentError, /command name/) do
        Faceplate::Generators::Completion.bash("")
      end
    end

    it "accepts safe command names" do
      Faceplate::Generators::Completion.bash("my-app").should contain "my-app"
      Faceplate::Generators::Completion.zsh("my_app").should contain "my_app"
      Faceplate::Generators::Completion.fish("my.app").should contain "my.app"
    end

    it "validates names through generate" do
      expect_raises(ArgumentError, /command name/) do
        Faceplate::Generators::Completion.generate("bash", CompletionSpec::App, command_name: "evil;rm")
      end
    end
  end

  describe "shell wrapper details" do
    it "escapes literal colons for zsh _describe" do
      out = Faceplate::Generators::Completion.zsh("colon-app")
      out.should contain "name=\"${name//:/\\\\:}\""
    end

    it "uses different fish function names for dash and underscore names" do
      dash = Faceplate::Generators::Completion.fish("foo-bar")
      underscore = Faceplate::Generators::Completion.fish("foo_bar")
      dash_func = dash.lines.find(&.starts_with?("function ")).not_nil!
      underscore_func = underscore.lines.find(&.starts_with?("function ")).not_nil!
      dash_func.should_not eq underscore_func
    end

    it "uses different bash function names for dash and underscore names" do
      dash = Faceplate::Generators::Completion.bash("foo-bar")
      underscore = Faceplate::Generators::Completion.bash("foo_bar")
      dash_line = dash.lines.find(&.starts_with?("complete -F ")).not_nil!
      underscore_line = underscore.lines.find(&.starts_with?("complete -F ")).not_nil!
      dash_line.should_not eq underscore_line
    end

    it "declares the minimum bash version" do
      out = Faceplate::Generators::Completion.generate("bash", CompletionSpec::App)
      out.should contain "Requires bash 4.4+"
    end

    it "guards against bash < 4.4 at runtime instead of erroring per TAB" do
      out = Faceplate::Generators::Completion.generate("bash", CompletionSpec::App)
      out.should contain "BASH_VERSINFO"
      out.should contain "COMPREPLY=(); return"
    end

    it "tests LC_ALL set-ness without the parse-time `[[ -v ]]` operator" do
      out = Faceplate::Generators::Completion.generate("bash", CompletionSpec::App)
      out.should_not contain "[[ -v"
      out.should contain %({LC_ALL+x})
    end

    status = Faceplate::CompletionEngine::FILE_COMPLETION_STATUS

    it "bash falls back to readline file completion on the file-completion status" do
      out = Faceplate::Generators::Completion.bash("app")
      out.should contain "-eq #{status}"
      out.should contain "compopt -o default"
    end

    it "zsh falls back to `_files` on the file-completion status" do
      out = Faceplate::Generators::Completion.zsh("app")
      out.should contain "-eq #{status}"
      out.should contain "_files"
      out.should contain %(compset -P "*=")
    end

    it "fish forces file completion via a predicated `-F` rule" do
      out = Faceplate::Generators::Completion.fish("app")
      out.should contain "function __faceplate_wants_files_app"
      out.should contain "test $status -eq #{status}"
      out.should contain "complete -c app -n '__faceplate_wants_files_app' -F"
    end
  end

  describe "schema validation" do
    it "surfaces schema collisions before emitting shell text" do
      expect_raises(Faceplate::InternalError, /subcommand name collision/) do
        Faceplate::Generators::Completion.generate("bash", CompletionSpec::CollisionRoot)
      end
    end

    it "generates cleanly when descendant schemas are valid" do
      out = Faceplate::Generators::Completion.generate("bash", CompletionSpec::ValidRoot, command_name: "valid-root")
      out.should contain "_faceplate_"
    end

    it "reports a bad command name before a descendant schema collision" do
      expect_raises(ArgumentError, /command name/) do
        Faceplate::Generators::Completion.generate("bash", CompletionSpec::CollisionRoot, command_name: "evil;rm")
      end
    end
  end

  describe "unsupported shells" do
    it "rejects powershell with a clear diagnostic" do
      expect_raises(Faceplate::ParseError, /unsupported shell/) do
        Faceplate::Generators::Completion.generate("powershell", CompletionSpec::App, command_name: "app")
      end
    end
  end
end
