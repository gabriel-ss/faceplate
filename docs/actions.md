# Run an action when a flag appears

Use `action` for a switch that runs a block, such as printing a release target.
Use a [flag or option](arguments.md) instead if `call` needs to know whether the
user supplied it. An action has no getter, stored value, source tracker, or
validator. It appears in `schema.actions`, not `schema.options`.

## Choose when the action runs

`ship --show-target --target prod` needs the parsed target but not the service.
Help and version should work even if `SHIP_TARGET` is invalid. Use a regular
action for the first case and `early: true` for the others.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

class Ship < Faceplate::Command
  version "1.2.3"
  argument service : String
  option target : Target = Target::Staging, env: "SHIP_TARGET"

  action :show_target, flag: "--show-target", description: "Print the release target and exit" do
    stdout.puts target.to_s.downcase
    raise Faceplate::Exit.new(0)
  end

  action :help, flag: "--help", short: "h", early: true, description: "Show help" do |ctx|
    ctx.stdout.puts "#{ctx.command_path.join(' ')} only previews releases."
    raise Faceplate::ShowHelp.new
  end

  action :version, flag: "--version", short: "V", early: true, description: "Show build details" do |ctx|
    ctx.stdout.puts "#{ctx.version} (#{ctx.env["BUILD"]? || "local"})"
    raise Faceplate::Exit.new(0)
  end

  def call : Int32?
    stdout.puts "Would deploy #{service} to #{target.to_s.downcase}"
    0
  end
end

Ship.run
```

A **regular action** takes no block arguments. It runs on the command instance
after successful dispatch and field population, so it sees even options that
follow it. Faceplate hasn't yet checked required fields, constraints, or
validators. Reading a missing required field can raise. Put work that depends on
valid input in `call` or a [before hook](hooks.md).

An **early action** runs in class scope before `initialize`, field conversion,
or environment lookup. It works on a router without a `call`, but cannot read
instance fields. Its optional `Faceplate::ActionContext` provides:

- `ctx.schema` for the resolved command, `ctx.command_path` starting with the
  display program name and using canonical verbs even for aliases, and
  `ctx.version` for the nearest version on that path or `nil`.
- `ctx.argv` with the full original arguments, including verbs, and `ctx.env`
  with the supplied environment. The path, arguments and environment are copies.
- `ctx.stdin`, `ctx.stdout` and `ctx.stderr` for injected I/O, including
  [test input and captured output](testing.md).

## Rename or replace help and version

Every command gets `--help`/`-h` and `--version`/`-V` as early actions by
default. They write to stdout and exit 0. Version prints `unknown` if no version
is set. To change the switches without changing the output:

- `builtin_version short: "v", description: "Show current version"` changes
  the shortcut and help text without moving the action or replacing its behavior.
  All five `builtin_*` macros accept a `description:` string expression. When
  both a flag and a verb are enabled, the same text labels both in the parent.
  Commands can [share the same shortcut](../README.md#sharing-options-and-built-ins)
  through inheritance or a module.
- `builtin_help flag: "--usage", short: "?"` renames both forms.
  `builtin_version short: false` drops only `-V`. `flag: false` removes both
  forms. A built-in cannot have only a short form.
- On a [router](commands.md), `builtin_help subcommand: "help"` also enables
  `ship help publish` for a registered `publish` command.
  `builtin_version subcommand: "version"` adds a version verb. These are
  separate subcommands, so don't add them to a class with positional arguments.
- `disable_builtins` disables all built-ins, including opt-in
  [generators](generators.md). Configure flag spellings before a concrete
  ancestor emits them.

To replace a default, match **both** its action name and long flag as above.
Supply the short form yourself to keep it. If you reuse the name with a
different flag, disable the original first. Replacing `--help` does not change
the `help` verb or [help on a bare router](commands.md#decide-what-runs-without-a-verb). Change the
[help template](help.md) to affect all three.

## Predict which action wins

Each occurrence runs once, in command-line order **within its phase**. All early
actions precede regular ones. Returning continues processing. The first action
to stop wins, so `ship --show-target --help` shows help without printing the
target.

- Declare `flag:`, `short:`, or both, outside `group` and `option_section`. Use
  `hidden: true` to omit an action from help. Actions take no values:
  `--help=false` and `-h=yes` are errors. A token consumed as an option value or
  following `--` does not fire an action.
- An early action can run before a later syntax or dispatch error. On a router,
  `ship --help bogus` shows help, but `ship bogus --help` reports the unknown
  command. If the early action returns normally, the error still stands.
  Dispatch or field population errors cancel regular actions.
- Raise `Faceplate::Exit.new(code)` to stop. Raise `Faceplate::ShowHelp.new` or
  `Faceplate::ShowVersion.new` to use the standard renderer.
  `Faceplate::ParseError` normally exits 2; other unhandled errors exit 1. Only
  regular action errors reach `on_error`.

Neither [parse-only use](embedding.md) nor [shell completion](completions.md)
executes action blocks.

[Faceplate overview](../README.md)
