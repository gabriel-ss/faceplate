require "../spec_helper"
require "./exhaustive"

private def run(argv : Array(String), stdin : IO? = nil, env : Hash(String, String) = {} of String => String)
  Faceplate::TestRunner.run(
    Exhaustive::App,
    argv,
    env: env,
    stdin: stdin || IO::Memory.new,
  )
end

describe "exhaustive integration" do
  describe "help" do
    it "renders the root help" do
      result = run(["--help"])
      result.success?.should be_true
      result.stdout.should contain "Demo CLI exercising every faceplate v0.1 feature"
      result.stdout.should contain "run"
      result.stdout.should contain "validate"
      result.stdout.should contain "db"
    end

    it "renders subcommand help" do
      result = run(["run", "--help"])
      result.success?.should be_true
      result.stdout.should contain "Run a task"
      result.stdout.should contain "--count"
      result.stdout.should contain "--mode"
      result.stdout.should contain "NAME"
    end

    it "renders nested subcommand help with the correct title" do
      result = run(["db", "migrate", "--help"])
      result.success?.should be_true
      result.stdout.should contain "Run pending migrations"
      result.stdout.should contain "--steps"
    end

    it "omits hidden options from help" do
      result = run(["run", "--help"])
      result.success?.should be_true
      result.stdout.should_not contain "--internal-flag"
    end

    it "renders custom value_name as the help placeholder (verbatim case)" do
      result = run(["run", "--help"])
      result.success?.should be_true
      result.stdout.should contain "--tag-name=name"
    end
  end

  describe "`builtin_help subcommand:` form" do
    it "`app help` renders the root help" do
      result = run(["help"])
      result.success?.should be_true
      result.stdout.should contain "Demo CLI exercising every faceplate v0.1 feature"
    end

    it "`app help <subcommand>` renders that subcommand's help" do
      result = run(["help", "run"])
      result.success?.should be_true
      result.stdout.should contain "Run a task"
      result.stdout.should contain "--count"
    end

    it "`app help <parent> <child>` walks the path to a nested command" do
      result = run(["help", "db", "migrate"])
      result.success?.should be_true
      result.stdout.should contain "Run pending migrations"
      result.stdout.should contain "--steps"
    end

    it "`app help <unknown>` errors with a `did you mean?` hint" do
      result = run(["help", "ru"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown subcommand"
      result.stderr.should contain %(did you mean "run")
    end

    it "`app help <good> <unknown>` errors at the failing segment" do
      result = run(["help", "db", "migrat"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown subcommand"
      result.stderr.should contain %(did you mean "migrate")
    end
  end

  describe "hidden kwarg (option parses but stays out of help)" do
    it "--internal-flag still works at the parser level" do
      result = run(["run", "--internal-flag", "secret", "task1"])
      result.success?.should be_true
    end
  end

  describe "version" do
    it "prints :auto resolved from shard.yml" do
      result = run(["--version"])
      result.success?.should be_true
      result.stdout.chomp.should eq "0.1.0"
    end
  end

  describe "dispatch" do
    it "resolves canonical name" do
      result = run(["run", "task1"])
      result.success?.should be_true
      result.stdout.should contain "name=task1"
    end

    it "resolves alias `r`" do
      result = run(["r", "task1"])
      result.success?.should be_true
      result.stdout.should contain "name=task1"
    end

    it "uses in-class name override for nested subcommand" do
      result = run(["db", "migrate"])
      result.success?.should be_true
      result.stdout.should contain "migrate"
    end

    it "uses union of registration-site and in-class aliases" do
      result = run(["db", "s"])
      result.success?.should be_true
      result.stdout.should contain "db status: ok"
    end

    it "Levenshtein suggests on misspelled root verb" do
      result = run(["runn", "task1"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      result.stderr.should contain %(did you mean "run")
    end

    it "Levenshtein suggests on misspelled nested verb" do
      result = run(["db", "mgrate"])
      result.exit_code.should eq 2
      result.stderr.should contain "unknown command"
      result.stderr.should contain "migrate"
    end
  end

  describe "type parsing" do
    it "Int32 / Float64 / Enum / Time::Span / Time RFC3339 / URI / Path / Parsable user type" do
      result = run([
        "run",
        "--count", "3",
        "--ratio", "0.75",
        "--mode", "thorough",
        "--timeout", "1h30m",
        "--started-at", "2026-06-20T12:00:00Z",
        "--endpoint", "https://example.com",
        "--output", "/tmp/out",
        "--origin", "37.7,-122.4",
        "task1",
      ])
      result.success?.should be_true
      result.stdout.should contain "count=3"
      result.stdout.should contain "ratio=0.75"
      result.stdout.should contain "mode=Thorough"
      result.stdout.should contain "timeout=01:30:00"
      result.stdout.should contain "2026-06-20"
      result.stdout.should contain "example.com"
      result.stdout.should contain "Coord"
    end

    it "raises ParseError on bad Int32" do
      result = run(["run", "--count", "garbage", "task1"])
      result.exit_code.should eq 2
      result.stderr.should contain "invalid value for `--count`"
    end

    it "raises ParseError on unknown enum value" do
      result = run(["run", "--mode", "fast", "task1"])
      result.exit_code.should eq 2
      result.stderr.should contain "invalid value for `--mode`"
    end
  end

  describe "inline validators" do
    it "rejects out-of-range option with the validator's message" do
      result = run(["run", "--count", "500", "task1"])
      result.exit_code.should eq 2
      result.stderr.should contain "--count"
      result.stderr.should contain "count must be 1-100"
    end

    it "rejects bad argument with a generic 'validation failed' message" do
      result = run(["run", ""])
      result.exit_code.should eq 2
      result.stderr.should contain "argument `<NAME>`"
    end

    it "passes when both validators succeed" do
      result = run(["run", "--count", "5", "task1"])
      result.success?.should be_true
    end
  end

  describe "Array(T) and Hash(K,V) field types" do
    it "accumulates repeat-form Array option values" do
      result = run(["run", "--labels", "alpha", "--labels", "beta", "task1"])
      result.success?.should be_true
      result.stdout.should contain %(labels=["alpha", "beta"])
    end

    it "leaves declared Array default in place when no occurrences" do
      result = run(["run", "task1"])
      result.success?.should be_true
      result.stdout.should contain %(labels=["default-label"])
    end

    it "accumulates Hash key=value pairs" do
      result = run(["run", "--headers", "Accept=json", "-H", "Content=plain", "task1"])
      result.success?.should be_true
      result.stdout.should contain "Accept"
      result.stdout.should contain "Content"
    end

    it "captures variadic positional arguments" do
      result = run(["run", "task1", "a.cr", "b.cr", "c.cr"])
      result.success?.should be_true
      result.stdout.should contain %(extras=["a.cr", "b.cr", "c.cr"])
    end

    it "captures post-`--` tokens into the variadic positional" do
      result = run(["run", "task1", "--", "--literal", "x.cr"])
      result.success?.should be_true
      result.stdout.should contain %(extras=["--literal", "x.cr"])
    end

    it "errors with clear message on malformed Hash value" do
      result = run(["run", "-H", "missing-equals", "task1"])
      result.exit_code.should eq 2
      result.stderr.should contain "key=value"
    end
  end

  describe "opt-in `negation:`" do
    it "defaults to the declared positive value" do
      result = run(["run", "task1"])
      result.success?.should be_true
      result.stdout.should contain "color=true"
    end

    it "the explicit negation form flips it to false" do
      result = run(["run", "--no-color", "task1"])
      result.success?.should be_true
      result.stdout.should contain "color=false"
    end

    it "surfaces the negation form in help (`--color / --no-color`)" do
      result = run(["run", "--help"])
      result.success?.should be_true
      result.stdout.should contain "--color / --no-color"
    end

    it "Levenshtein hints toward the negation name on a typo" do
      result = run(["run", "--no-colur", "task1"])
      result.exit_code.should eq 2
      result.stderr.should contain %(did you mean "--no-color")
    end
  end

  describe "source precedence" do
    it "argv beats env" do
      result = run(["run", "--count", "9", "task1"], env: {"COUNT" => "5"})
      result.success?.should be_true
      result.stdout.should contain "count=9"
    end

    it "env beats defaults" do
      result = run(["run", "task1"], env: {"COUNT" => "5"})
      result.success?.should be_true
      result.stdout.should contain "count=5"
    end
  end

  describe "per-flag `requires:`" do
    it "rejects --timeout without --host" do
      result = run(["validate", "--token", "x", "--check-syntax", "--timeout", "500"])
      result.exit_code.should eq 2
      result.stderr.should contain "--timeout"
      result.stderr.should contain "requires"
      result.stderr.should contain "--host"
    end

    it "accepts --timeout when --host (and transitively --port) are set" do
      result = run(["validate", "--token", "x", "--check-syntax",
                    "--host", "h", "--port", "9000", "--timeout", "500"])
      result.success?.should be_true
      result.stdout.should contain "timeout=500"
    end
  end

  describe "constraint groups" do
    it ":exactly_one — fails when none set" do
      result = run(["validate", "--check-syntax"])
      result.exit_code.should eq 2
      result.stderr.should contain "exactly one"
    end

    it ":at_least_one — fails when none of the checks are set" do
      result = run(["validate", "--token", "x"])
      result.exit_code.should eq 2
      result.stderr.should contain "at least one"
    end

    it ":at_most_one — fails when two set" do
      result = run(["validate", "--token", "x", "--check-syntax", "--strict", "--permissive"])
      result.exit_code.should eq 2
      result.stderr.should contain "at most one"
    end

    it ":together — fails on partial" do
      result = run(["validate", "--token", "x", "--check-syntax", "--host", "h"])
      result.exit_code.should eq 2
      result.stderr.should contain "together"
    end

    it "happy path: all four groups satisfied" do
      result = run(["validate", "--token", "x", "--check-syntax", "--host", "h", "--port", "9000"])
      result.success?.should be_true
    end
  end

  describe "hooks" do
    it "before/after hooks fire when verbosity > 0 (shared count flag, pre-verb)" do
      result = run(["-v", "run", "task1"])
      result.success?.should be_true
      result.stdout.should contain "before: starting run for task1"
      result.stdout.should contain "after: run for task1 done"
    end

    it "shared count flag also fires when given AFTER the subcommand verb" do
      result = run(["run", "-v", "task1"])
      result.success?.should be_true
      result.stdout.should contain "before: starting run for task1"
      result.stdout.should contain "after: run for task1 done"
    end

    it "second verbosity tier fires at -vv" do
      result = run(["-vv", "run", "task1"])
      result.success?.should be_true
      result.stdout.should contain "before: VERY verbose mode"
    end

    it "hooks stay quiet when no -v is given" do
      result = run(["run", "task1"])
      result.success?.should be_true
      result.stdout.should_not contain "before: starting"
      result.stdout.should_not contain "after:"
    end
  end

  describe "stdin pipe" do
    it "echo command upcases stdin" do
      result = run(["echo"], stdin: IO::Memory.new("hello world"))
      result.success?.should be_true
      result.stdout.should contain "HELLO WORLD"
    end

    it "echo --downcase honors the flag" do
      result = run(["echo", "--downcase"], stdin: IO::Memory.new("HELLO"))
      result.success?.should be_true
      result.stdout.should contain "hello"
    end
  end

  describe "per-section help override" do
    it "Echo's overridden format_usage replaces the usage line" do
      result = run(["echo", "--help"])
      result.success?.should be_true
      result.stdout.should contain "<stdin> | "
      result.stdout.should contain "echo [OPTIONS]"
    end

    it "non-overridden sections fall through (description still renders)" do
      result = run(["echo", "--help"])
      result.success?.should be_true
      result.stdout.should contain "Read from stdin"
      result.stdout.should contain "--downcase"
    end
  end

  describe "command grouping in root help" do
    it "renders Workflow and Infrastructure sub-headings" do
      result = run(["--help"])
      result.success?.should be_true
      result.stdout.should contain "Workflow:"
      result.stdout.should contain "Infrastructure:"
    end

    it "renders ungrouped Echo before the first group heading" do
      result = run(["--help"])
      cmds_idx = result.stdout.index("Commands:").not_nil!
      echo_idx = result.stdout.index("echo", cmds_idx).not_nil!
      workflow_idx = result.stdout.index("Workflow:").not_nil!
      echo_idx.should be < workflow_idx
    end
  end

  describe "dynamic completion callback (unified protocol)" do
    it "`__faceplate_complete` returns prefix-filtered candidates for --preset" do
      result = run(["__faceplate_complete", "--", "run", "--preset", "full"])
      result.success?.should be_true
      result.stdout.lines.should eq ["full-release"]
    end

    it "empty prefix returns all candidates" do
      result = run(["__faceplate_complete", "--", "run", "--preset", ""])
      result.success?.should be_true
      result.stdout.lines.should eq ["debug", "release", "minimal-debug", "full-release"]
    end

    it "generated bash script forwards to `__faceplate_complete --` (unified callback)" do
      result = run(["--generate-completion", "bash"])
      result.success?.should be_true
      result.stdout.should contain "__faceplate_complete --"
    end

    it "generated fish script forwards to `__faceplate_complete --` (unified callback)" do
      result = run(["--generate-completion", "fish"])
      result.success?.should be_true
      result.stdout.should contain "__faceplate_complete --"
    end

    it "positional-argument callback fires after subcommand verb" do
      result = run(["__faceplate_complete", "--", "run", "task"])
      result.success?.should be_true
      out = result.stdout
      out.should contain "task1"
      out.should contain "task-deploy"
      out.should_not contain "task1\n2"
    end

    it "positional callback honors the partial prefix" do
      result = run(["__faceplate_complete", "--", "run", "task-d"])
      result.success?.should be_true
      out = result.stdout.lines
      out.should contain "task-deploy"
      out.should_not contain "task1"
    end
  end

  describe "generators" do
    it "--generate-completion bash" do
      result = run(["--generate-completion", "bash"])
      result.success?.should be_true
      result.stdout.should contain "complete -F"
    end

    it "--generate-completion zsh" do
      result = run(["--generate-completion", "zsh"])
      result.success?.should be_true
      result.stdout.should contain "#compdef"
    end

    it "--generate-completion fish" do
      result = run(["--generate-completion", "fish"])
      result.success?.should be_true
      result.stdout.should contain "complete -c"
    end

    it "--generate-completion drops powershell as unsupported" do
      result = run(["--generate-completion", "powershell"])
      result.exit_code.should eq 2
      result.stderr.should contain "unsupported shell"
    end

    it "--generate-man emits roff with subcommand subsections" do
      result = run(["--generate-man"])
      result.success?.should be_true
      result.stdout.should contain ".TH"
      result.stdout.should contain ".SH SUBCOMMANDS"
      result.stdout.should contain "run"
      result.stdout.should contain "db migrate"
    end

    it "--generate-docs emits Markdown with per-subcommand sections" do
      result = run(["--generate-docs"])
      result.success?.should be_true
      result.stdout.should contain "## "
      result.stdout.should contain " run"
      result.stdout.should contain " db migrate"
    end
  end
end
