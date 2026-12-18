# Parse arguments, options, and flags

For `ship publish payments --target prod`, make `payments` a positional
`argument` and `--target` a named `option`. Use a `flag` for a switch that
starts off. This example prints a preview without publishing anything.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

class Publish < Faceplate::Command
  argument service : String, description: "Service to publish"
  option target : Target = Target::Staging do
    short "t"
    env "SHIP_TARGET"
    description "Where to publish"
  end
  option label : Hash(String, String), value_name: "KEY=VALUE"
  flag details, short: "d"

  def call : Int32?
    stdout.puts "Would publish #{service} to #{target.to_s.downcase}"
    label.each { |key, value| stdout.puts "#{key}=#{value}" } if details?
    0
  end
end

class Ship < Faceplate::Command
  subcommand Publish
end

Ship.run
```

Try `ship publish payments -dtprod --label team=billing`. The getters
`service`, `target`, and `label` return their declared Crystal types.
`flag details` is shorthand for `option details : Bool = false` and gives
you both `details` and `details?`.

## Choose which inputs are required

A non-nilable scalar without a default is required. Give it a default or use
a nilable type like `option tag : String?` to allow omission. A `Bool` option needs
an explicit default. Collections default to empty.

Declare required positionals first, then optional ones. A final
`argument services : Array(String)` collects zero or more remaining
positionals. A command can take positionals or register [subcommands](commands.md),
not both.

Read fields in `call` or a [before hook](hooks.md), not in `initialize`.
Construction happens before input is applied. Reading a required field then
raises an error; other getters still return their initial values.

## Forward arguments to another program

Mark the positional that should stop option parsing with `passthrough: true`.
Faceplate parses that positional normally. Every token after it, including
`--help`, a recognized wrapper option, or a literal `--`, is positional.

For `COMMAND [ARGS...]`, mark the required command, not the optional array:

```crystal
require "faceplate"

class Wrapper < Faceplate::Command
  option file : Path?, short: "f"
  argument command : String, passthrough: true
  argument args : Array(String)
end

plan = Wrapper.parse(%w[-f prod.env grep -f patterns.txt])
puts plan.file
puts plan.command
p plan.args
```

The wrapper gets `prod.env`, the required command is `grep`, and `args` is
`["-f", "patterns.txt"]`. `Wrapper.parse(%w[ls -la])` works without a
separator. To pass a command whose name starts with a dash, put `--` **before**
the command. A `--` after the command is forwarded instead.

If you want the program and its arguments together, mark the final
`Array(String)` instead. Forwarding starts at the **first element of that
array**. Only one positional per command may set the boundary.

```crystal
require "faceplate"

class Remote < Faceplate::Command
  argument host : String
  flag trace
  argument args : Array(String), passthrough: true
end

plan = Remote.parse(%w[server --trace git log --help -- file])
puts plan.trace?
p plan.args
```

This prints `true` and `["git", "log", "--help", "--", "file"]`. The host
alone doesn't start forwarding. Unknown options before `git` still fail.
To forward a flag as the first value, use `server -- --trace`: Faceplate
consumes the separator and puts `--trace` in `args`. [Completion](completions.md)
stops suggesting wrapper options at the same boundary.

## Set names and help text

Use keywords such as `short: "t"` or setters like `short "t"` in a field
block. Set each property only once. All three declarations accept:

- `description:` for [help text](help.md).
- `value_name:` for a value placeholder. An explicit label replaces the
  enum choices in help, not in validation or completion. Switches and
  counts take no value, so they have no placeholder.
- `default_desc:` to describe a default or `default_desc: false` to hide
  it. Neither changes the parsed value. Don't supply display text on a
  required field. Faceplate shows simple literal defaults automatically,
  but doesn't run default initializers to build help.
- `hidden: true` to keep a field out of help, generated docs, man pages, and
  completions. It still parses. A hidden required option needs `env:`.
  Hidden positionals must be optional and follow all visible positionals.

`description:`, `value_name:` and `default_desc:` accept `String` expressions
such as constants or method calls. Faceplate evaluates them in the declaring
scope when building the cached schema. Field blocks can also contain
[validation](validation.md) and [completion](completions.md) blocks.

For `option` and `flag`, give names without leading dashes:

- `short: "dD"` binds both `-d` and `-D`. By default `-h` and `-V` belong
  to the help and version [actions](actions.md).
- `long:` replaces the default spelling, which changes underscores to
  hyphens. Generated getters (including predicates like `verbose?`) can't
  shadow methods callable without arguments, even in ancestors or mixins.
  If you already have `output`, use `option output_path : Path?, long: "output"`
  to keep `--output`.
- `aliases: %w[destination]` adds `--destination` without removing the
  primary long name.

Use `env:` and `env_split:` for environment input, `negation:` for an
inverse switch, `accumulate:` for a count, and `requires:` for
[dependencies](validation.md#make-one-option-depend-on-another).

## Choose a type

| Type | Accepted input |
| --- | --- |
| `String`, `Path` | Raw text or a path. Constructing a path does not check that it exists. |
| `Int8`, `Int16`, `Int32`, `Int64` and their `UInt` equivalents | Integers in range for that type. |
| `Float32`, `Float64` | Finite numbers. Neither floats nor integers accept surrounding whitespace. |
| `Bool` | `true`, `1`, `yes`, `on` or `false`, `0`, `no`, `off`, ignoring case. |
| Plain `Enum` | A member such as `staging` or `prod`. Use `Array(T)` for multiple choices, not an `@[Flags]` enum. |
| `URI` | Anything `URI.parse` accepts. Validate the scheme and host separately if required. |
| `Time` | An RFC 3339 timestamp such as `2026-05-01T10:00:00Z`. |
| `Time::Span` | Whole units in descending order, each at most once: `d`, `h`, `m`, `s`, `ms`, `us`, `ns`. For example, `1h30m`. |

Repeat an `Array(T)` option to append values in order. Repeat a `Hash(K, V)`
option to collect `key=value` pairs. Faceplate splits at the first `=`,
rejects empty keys, and keeps the last value for a repeated key. An empty
value is fine if its type accepts it. Hashes are options only.

Use `T?` for a single optional scalar. Collections cannot be nilable or
nested, and their elements, keys, and values must each be a single
non-nilable type. Type aliases work like the underlying type.

## Read command-line values

- `--target prod`, `--target=prod`, `-t prod`, `-tprod`, and `-t=prod` are
  equivalent. In a short cluster, the first option that takes a value
  consumes the rest of the cluster. For repeated scalars the last value wins.
- A bare `--details` sets the switch to true. Use `--details=false` to turn
  it off, not `-d=false` or `--details false`. With `negation: "no-details"`,
  `--no-details` and `--no-details=true` set false; `--no-details=false`
  sets true.
- `option notify : Bool?` takes a value. Omission gives `nil`; use
  `--notify=true` or `--notify=false` for an explicit choice. A bare
  `--notify` at the end is an error.
- `option verbosity : Int32 = 0, short: "v", accumulate: true` counts
  occurrences. Use `-vvv` for three, not `-v3` or `--verbosity=3`. A count
  needs an integer type and a literal zero default. An explicit `env:`
  binding sets the count directly; argv starts counting from zero.
- `--` ends option and verb recognition. Use `ship publish -- -payments`
  for a service name starting with a dash. A pending value takes priority:
  `--tag --` assigns the string `"--"`. A recognized subcommand, however,
  wins over a pending value. See [option scope](commands.md#put-flags-where-they-work).

## Check where a value came from

**Command line beats environment, which beats defaults.** Faceplate reads
only explicitly bound variables. With `--target prod`, it never parses
`SHIP_TARGET`, even if that variable contains an invalid value.

An exported empty variable is still input. `SHIP_TARGET=` fails enum parsing;
unset the variable to use the default. For collections, add `env: "SHIP_TAGS"`
and `env_split: ","` to split `SHIP_TAGS=a,b` into two items. An entirely empty
split input leaves the default intact, but `a,` includes an empty second
item. Without `env_split:`, the whole string is one item. The winning source
replaces the entire collection rather than extending a lower-priority one.

Use `.parse` to inspect the validated command without executing it. This
example also gives the service name its own type so every caller gets the
same naming rules.

```crystal
require "faceplate"

struct ServiceName
  include Faceplate::Parsable

  getter text : String

  def initialize(@text)
  end

  def self.parse(raw : String) : self
    unless raw.matches?(/\A[a-z][a-z0-9]*(-[a-z0-9]+)*\z/)
      raise ArgumentError.new("expected a service name like payments-api")
    end
    new(raw)
  end
end

class Publish < Faceplate::Command
  argument service : ServiceName
  option replicas : Int32 = 2, env: "SHIP_REPLICAS"
end

plan = Publish.parse(%w[payments-api --replicas=2], env: {"SHIP_REPLICAS" => "bad"})
puts "Would publish #{plan.service.text} with #{plan.replicas} replicas"
puts plan.source_of(:replicas)
puts plan.provided?(:replicas)
```

Here `--replicas=2` matches the default but overrides the invalid environment
value. `source_of(:replicas)` reports `Argv` and `provided?(:replicas)` is true.

`source_of` returns `Faceplate::Source::Argv`, `Env`, or `Default`. Test
with `.argv?`, `.env?`, or `.default?`. Omitted nilables and unsupplied
collections count as defaults. `provided?` is true for argv or env, even
for `false`, `0`, an empty string, or a value equal to the default.
[Constraints](validation.md) treat false switches and zero counts differently.

Use the declared field name, not a spelling or alias. Symbol literals are
checked at compile time on a concrete command. For a dynamic name or a
command tree's resolved leaf, use `plan.source_of("replicas")`. Unknown
strings raise `ArgumentError`. Actions have no field to inspect. See
[embedding](embedding.md) for parsing a command tree.

## Reject invalid custom values

As in `ServiceName`, include `Faceplate::Parsable` and define
`self.parse(raw : String) : self`. The parser works for options, arguments,
`ServiceName?`, `Array(ServiceName)`, and hash keys or values.

Raise `ArgumentError` or `Faceplate::ParseError` to report bad input with a
field or environment label. `.parse` raises `Faceplate::ParseError`; `.run`
reports the error and exits with status 2. Faceplate also recognizes
`TypeCastError`, `OverflowError`, `Time::Format::Error`, and `URI::Error`.
Don't rely on other exceptions for invalid input: an unexpected exception
from argv normally exits 1 without a field label, while environment parsing
wraps ordinary exceptions as input errors.

[Back to the README](../README.md) · [Test parsing and errors](testing.md)
