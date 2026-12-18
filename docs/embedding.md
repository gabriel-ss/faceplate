# Use a command from another Crystal program

[Faceplate](../README.md) gives you three ways to invoke the same command.
Choose based on who should run the handler and who should decide when the
process exits.

| Entry point | Runs the command? | Result |
|---|---|---|
| `Ship.parse(argv, env: env)` | No | A validated command, or an exception |
| `Faceplate::Runtime.run(Ship, argv, env: env)` | Yes | An `Int32` exit code; your process keeps running |
| `Ship.run` | Yes | Exits the process with that code |

In every case, pass only the arguments that follow the program name. Pass
`%w[publish api]`, not `%w[ship publish api]`. If omitted, `argv` and `env`
come from the process's `ARGV` and `ENV`. Faceplate looks up variables as
needed. Pass `env: ENV.to_h` to take a snapshot instead, or supply a
`Hash(String, String)` to replace the process environment for this invocation.
Missing keys in that hash never fall back to `ENV`.

Early actions and completion callbacks get a fresh copy when they read
`ctx.env`. Changing it does not affect the process or the caller's hash.
`TestRunner` still uses an empty environment unless you pass `env:`.

## Get typed input without running the CLI

Suppose `ship` also has a scheduler that needs the same input checks as the
executable. The scheduler can parse a job and decide what to do with it.
A class used only for parsing doesn't need a `call` method.

```crystal
require "faceplate"

class Publish < Faceplate::Command
  argument service : String
  option replicas : Int32 = 1, env: "REPLICAS" do
    validate { |count| count.in?(1..20) || "choose between 1 and 20" }
  end
end

class Rollback < Faceplate::Command
  argument service : String
end

class Ship < Faceplate::Command
  subcommand Publish
  subcommand Rollback
end

begin
  job = Ship.parse(%w[publish api], env: {"REPLICAS" => "3"})
  case job
  when Publish
    puts "Queue #{job.service} with #{job.replicas} replicas"
  when Rollback
    puts "Restore #{job.service}"
  end
rescue err : Faceplate::ParseError
  STDERR.puts "Job rejected: #{err.message}"
end
```

`Publish.parse` returns a `Publish`. `Ship.parse` returns the selected command
as a `Faceplate::Command`, so narrow it with `case` or `as` before reading
command-specific fields. A router without its own handler needs a verb;
`Ship.parse([] of String)` raises `Faceplate::ParseError`.

Parsing checks required fields, groups, dependencies and validators. It doesn't
run [actions](actions.md), [hooks](hooks.md) or `call`. Even `--help` and
`--version` are only syntax-checked; they don't print or bypass validation.
Constructors, custom parsers and validators still execute. Keep side effects
out of them if you need silent parsing.

To distinguish an explicit value from a default, use
[`source_of` and `provided?`](arguments.md#check-where-a-value-came-from).
A scheduler can apply its own fallback only when `job.provided?(:replicas)`
is false, without guessing from the numeric value.

## Run the handler and keep control of the process

`Runtime.run` is useful in a REPL, a script that invokes several commands,
or a host that needs to route diagnostics to its own log. It runs the same
lifecycle as `Ship.run` but returns instead of calling `exit`.

```crystal
require "faceplate"

class Ship < Faceplate::Command
  argument service : String
  flag prod

  def call : Int32?
    stdout.puts "Preview #{service} on #{prod? ? "production" : "staging"}"
    0
  end
end

output = IO::Memory.new
errors = IO::Memory.new
status = Faceplate::Runtime.run(Ship, %w[api --prod],
  env: {} of String => String,
  stdin: IO::Memory.new, stdout: output, stderr: errors,
  program_name: "ship")

puts status.zero? ? output.to_s : errors.to_s
```

Use `stdin`, `stdout` and `stderr` on the command instance to respect the
caller's streams. They default to the process streams and are injected after
construction. `program_name:` controls the name in usage, help and generated
artifacts. It defaults to the invoked binary's basename, not the class name.

## Interpret an exit code

| Outcome | Status | Output |
|---|---:|---|
| `call` returns `nil` or `0` | 0 | Whatever the handler wrote |
| Help (including a bare router by default), version or successful generation | 0 | stdout |
| Bad input or a missing verb with `require_subcommand` | 2 | Diagnostic or usage on stderr |
| Unhandled exception | 1 | Message on stderr |
| `call` returns another integer or raises `Faceplate::Exit` | Chosen code | An optional `Exit` message goes to stderr |

Return codes outside `0..255` become `255`. Set `FACEPLATE_BACKTRACE=1` in
the supplied environment to include a backtrace for unhandled exceptions.
Running a parse-only leaf that declares fields but has no `call` is a wiring
error, not a successful no-op.

**Concurrent hosts:** `Runtime.run` temporarily changes the process-wide
`Colorize.enabled` setting and restores it on return. Serialize runs across
fibers to avoid mixing color settings. For test cases, [use `TestRunner`](testing.md)
to capture both streams without setting up buffers yourself.
