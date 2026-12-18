# Faceplate

Build command-line tools in Crystal. Declare typed arguments once and Faceplate
uses them to parse input, validate it, and generate help, shell completions,
Markdown documentation, and man pages.

**Crystal 1.20.2+** · **No external dependencies** · [MIT](LICENSE-MIT) or [0BSD](LICENSE-0BSD)

[Quick start](#quick-start) · [Field reference](#declaring-arguments) · [Subcommands](#adding-subcommands) · [Guides](#guides) · [Examples](#examples)

## Quick start

Add Faceplate to your project's `shard.yml` and run `shards install`:

```yaml
dependencies:
  faceplate:
    github: gabriel-ss/faceplate
```

Let's build `ship`, a CLI that previews a release. It prints a plan without
contacting a cluster. The user must choose one target, and the replica count
can come from a flag or the environment.

**`src/publish.cr`**

```crystal
require "faceplate"

class Publish < Faceplate::Command
  description "Preview a release without deploying it"

  argument service : String, description: "Service to release"
  option replicas : Int32 = 1, short: "r", env: "REPLICAS" do
    description "Number of instances"
    validate { |count| count.in?(1..20) || "choose between 1 and 20" }
  end

  group :target, require: :exactly_one do
    flag staging, description: "Use the staging cluster"
    flag prod, description: "Use the production cluster"
  end

  def call : Int32?
    target = prod? ? "production" : "staging"
    stdout.puts "#{service} -> #{target} (replicas: #{replicas})"
    0
  end
end
```

**`src/ship.cr`**

```crystal
require "./publish"

Publish.run
```

`Publish.run` parses the arguments, calls `Publish#call` on success, and exits
with its return code (`0` or `nil` means success). Keep `.run` in the executable
so tests can require the class without starting the CLI. Write to `stdout` and
`stderr` so callers can capture the output.

```console
$ crystal build src/ship.cr -o ship
$ ./ship api --staging
api -> staging (replicas: 1)
$ REPLICAS=3 ./ship api --prod
api -> production (replicas: 3)
$ ./ship api --prod -r 4
api -> production (replicas: 4)
```

Here's the help page those declarations produce:

```console
$ ./ship --help
ship

Preview a release without deploying it

Usage: ship [OPTIONS] <SERVICE>

Arguments:
  SERVICE                Service to release

Options:
  -h, --help                         Show this help
  -V, --version                      Show version
  -r, --replicas=REPLICAS            Number of instances [env: REPLICAS] [default: 1]
      --staging                      Use the staging cluster
      --prod                         Use the production cluster

Groups:
  target (exactly_one): --staging, --prod
```

## Why Faceplate?

- **Write the handler against Crystal types.** By the time `call` runs,
  `replicas` is an `Int32` in range and exactly one target is selected.
- **Catch declaration mistakes at compile time.** Duplicate flags, invalid
  positional ordering, and dependencies on unknown fields fail the build.
- **Choose how much of the CLI to run.** Use `.parse` for data, `.run` for
  an executable, or `TestRunner` to exercise the whole command in a spec.

## Declaring arguments

`argument` consumes a positional value, `option` gives a value a name, and
`flag` is a boolean switch that defaults to `false`. These are independent
examples of declarations inside a command:

| Declaration | Example input | What the handler gets |
|---|---|---|
| `argument file : Path` | `config.yml` | A required `Path` |
| `argument files : Array(Path)` | `a.txt b.txt` | Zero or more paths |
| `argument args : Array(String), passthrough: true` | `grep -f pats.txt` | `["grep", "-f", "pats.txt"]` |
| `option port : UInt16` | `--port 8080` | A required number |
| `option port : UInt16 = 8080` | `--port=9000` | `8080` if omitted |
| `option token : String?` | `--token abc` | `nil` if omitted |
| `flag dry_run, short: "n"` | `-n` or `--dry-run` | `dry_run?` is `true` |
| `option color : Bool = true, negation: "no-color"` | `--no-color` | `color?` is `false` |
| `option verbosity : Int32 = 0, short: "v", accumulate: true` | `-vvv` | `3` |
| `option tag : Array(String)` | `--tag web --tag api` | `["web", "api"]` |
| `option label : Hash(String, String)` | `--label team=ops` | `{"team" => "ops"}` |

Faceplate also parses enums, floats, `URI`, RFC 3339 timestamps, durations
like `1h30m`, and [your own types](docs/arguments.md#reject-invalid-custom-values).
For a repeated option, a scalar keeps the last value and an array collects
all values. Put a variadic positional last. For a [wrapper](docs/arguments.md#forward-arguments-to-another-program)
with `COMMAND [ARGS...]`, put `passthrough: true` on the required `command`
argument so `ls -la` forwards `-la` instead of parsing it as a wrapper flag.

## Validation and errors

A mistyped option, a failed validator, and conflicting flags produce different
messages. All three go to stderr, exit with status `2`, and skip `call`.

```console
$ ./ship api --prod --replics 3
error: unknown option "--replics" (did you mean "--replicas"?)
$ ./ship api --prod --replicas 0
error: `--replicas`: choose between 1 and 20
$ ./ship api --staging --prod
error: group `target` requires exactly one of --staging, --prod (set: --staging, --prod)
```

Use `validate` for an individual value, `requires:` for a one-way dependency,
and `group` for a rule across fields. The [validation guide](docs/validation.md)
covers all four group rules and what counts as set.

## Adding subcommands

Keep `Publish` unchanged. Replace **`src/ship.cr`** with the following to
add `ship release publish` and `ship release rollback`. The two classes
without `call` route to a child. With no verb they print help and exit 0.
Use [`require_subcommand`](docs/commands.md#decide-what-runs-without-a-verb)
if omitting the verb should instead fail with status 2.

```crystal
require "./publish"

class Rollback < Faceplate::Command
  description "Preview a rollback"
  argument service : String
  option to : String?

  def call : Int32?
    stdout.puts "#{service} -> #{to || "previous release"}"
    0
  end
end

class Release < Faceplate::Command
  description "Manage service releases"
  subcommand Publish, aliases: %w[push]
  subcommand Rollback
end

class Ship < Faceplate::Command
  version "1.0.0"
  subcommand Release
  builtin_completion
  builtin_man
  builtin_docs
end

Ship.run
```

```console
$ crystal build src/ship.cr -o ship
$ ./ship release --help
ship release 1.0.0

Manage service releases

Usage: ship release [OPTIONS] COMMAND [ARGS...]

Options:
  -h, --help                         Show this help
  -V, --version                      Show version

Commands:
  publish (push)         Preview a release without deploying it
  rollback               Preview a rollback
$ ./ship release push api --prod -r 2
api -> production (replicas: 2)
$ ./ship release rollback api --to v1.8
api -> v1.8
```

**Options belong to the command that declares them.** Put `--prod` after
`publish`, not on `ship`.

## Sharing options and built-ins

You can share declarations through an **abstract base class**, a **module**,
or both. Either approach works for a few commands or the entire CLI.

A root's version string is available to its children, but registering a child
doesn't copy flag spellings. In this example, `ship -v` and `ship publish -v`
both print `1.0.0` because both classes inherit `ShipCommand`. Only `Publish`
includes `TargetOptions`, so only `publish` accepts `--target`.

```crystal
require "faceplate"

abstract class ShipCommand < Faceplate::Command
  version "1.0.0"
  builtin_version short: "v", description: "Show current version"
end

module TargetOptions
  macro included
    option target : String = "staging", short: "t"
  end
end

class Publish < ShipCommand
  include TargetOptions
  argument service : String

  def call : Int32?
    stdout.puts "#{service} -> #{target}"
    0
  end
end

class Status < ShipCommand
  def call : Int32?
    stdout.puts "Ready"
    0
  end
end

class Ship < ShipCommand
  subcommand Publish
  subcommand Status
end

Ship.run
```

Include `TargetOptions` on another command to give it the same `-t` and
`--target` options. To accept an option before or after a verb, share it
with the routers along that path as well as the leaf. See [commands and
shared flags](docs/commands.md).

## Parsing without execution

Already have a `main`? Use `.parse` to get a validated command without running
its actions, hooks, or handler. Invalid input raises `Faceplate::ParseError`.

Save this as **`src/inspect.cr`** and run `crystal run src/inspect.cr`:

```crystal
require "./publish"

plan = Publish.parse(%w[api --prod -r 2], env: {"REPLICAS" => "5"})
puts plan.replicas
puts plan.source_of(:replicas)
puts plan.provided?(:staging)
```

This prints `2`, `Argv`, and `false`. Command-line input wins over an explicit
`env:` binding, which wins over the default. `provided?` distinguishes an
explicit `false` or `0` from an omitted value. For a command tree, `.parse`
returns the selected leaf.

To run a handler without exiting the host process, use
[`Faceplate::Runtime.run`](docs/embedding.md#run-the-handler-and-keep-control-of-the-process).
It returns the exit code instead.

## Testing

Save this as **`spec/publish_spec.cr`** and run `crystal spec`. No subprocess
or changes to the real environment are needed.

```crystal
require "spec"
require "../src/publish"

describe Publish do
  it "uses the replica count from the environment" do
    result = Faceplate::TestRunner.run(Publish, %w[api --prod], env: {"REPLICAS" => "3"})
    result.success?.should be_true
    result.stdout.should eq "api -> production (replicas: 3)\n"
  end

  it "rejects conflicting targets before calling the handler" do
    result = Faceplate::TestRunner.run(Publish, %w[api --staging --prod])
    result.exit_code.should eq 2
    result.stderr.should contain "exactly one"
    result.stdout.should be_empty
  end
end
```

## Shell completions and documentation

The three `builtin_*` declarations on `Ship` enable these commands. They write
to stdout, so you choose where the files go:

```sh
./ship --generate-completion bash > ship.bash
./ship --generate-man > ship.1
./ship --generate-docs > ship.md
```

[Install completions](docs/completions.md) for Bash, Zsh, or Fish, or
[generate the reference pages](docs/generators.md) as part of a release.

## Guides

Each guide uses standalone examples. For a CLI example ending in `Ship.run`,
save the block as `ship.cr`, build it with `crystal build ship.cr -o ship`,
and use `./ship` if the executable isn't on your `PATH`.

| I want to… | Read |
|---|---|
| Parse a custom type or inspect where a value came from | [Arguments and options](docs/arguments.md) |
| Organize a command tree and share flags | [Commands](docs/commands.md) |
| Require, exclude, or validate combinations of fields | [Validation](docs/validation.md) |
| Run code for a flag or replace `--version` | [Actions](docs/actions.md) |
| Set up resources, clean up, and handle failures | [Hooks](docs/hooks.md) |
| Customize usage, examples, and help sections | [Help](docs/help.md) |
| Suggest values as the user types | [Shell completions](docs/completions.md) |
| Publish Markdown or a man page | [Generators](docs/generators.md) |
| Get an exit code without exiting my process | [Embedding](docs/embedding.md) |
| Supply stdin and assert on stdout, stderr, and status | [Testing](docs/testing.md) |

## Examples

From a checkout of this repository:

| Example | Try it |
|---|---|
| [Log linter](examples/loglint.cr): enums, counters, validators | `crystal run examples/loglint.cr -- --help` |
| [Notes](examples/notes.cr): grouped commands and aliases | `crystal run examples/notes.cr -- list` |
| [Deploy](examples/deploy.cr): nested commands, hooks, dynamic completion | `crystal run examples/deploy.cr -- app build --staging --dry-run api` |

## Contributing

Fork the repository, create a branch, and add a spec for your change. Run
`crystal tool format --check src spec examples`, `ameba` (1.7.0), and
`crystal spec` before opening a pull request. The compile-error specs invoke
the compiler for each case. For a quick check, run a single file such as
`crystal spec spec/faceplate/schema_spec.cr`.

[CI](.github/workflows/ci.yml) runs the specs in batches on the minimum
supported Crystal version and the latest stable release. It checks library
reachability against all specs together, since any single CLI uses only a
subset of Faceplate. Install Bash, Zsh, and Fish to exercise all shell tests.

## License

Choose either [MIT](LICENSE-MIT) or [0BSD](LICENSE-0BSD).
