# Set up a command, handle errors, and clean up

Use `before` for setup that needs validated inputs, `after` for cleanup once
`call` starts, and `on_error` to add context to failures. All three run on the
command instance and can write to the injected `stdout` and `stderr`.

## Trace a release preview

Try `ship api --target staging` for a successful preview.
`ship api --target prod` simulates a production policy failure inside `call`.
Run `ship` with no arguments to see what happens when validation fails before
setup.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

abstract class ReleaseCommand < Faceplate::Command
  option target : Target = Target::Staging, env: "SHIP_TARGET"

  before { stderr.puts "Target: #{target.to_s.downcase}" }
  after { stderr.puts "Preview finished" }
  on_error { |err| stderr.puts "Release preview failed (#{err.class})" }
end

class Ship < ReleaseCommand
  argument service : String

  before { stderr.puts "Checking #{service}" }
  after { stderr.puts "Finished checking #{service}" }

  def call : Int32?
    raise "Production releases are paused" if target.prod?
    stdout.puts "Would deploy #{service} to #{target.to_s.downcase}"
    0
  end
end

Ship.run
```

## Follow the execution order

1. Faceplate resolves the command and runs [early actions](actions.md). It
   constructs the selected command, then injects I/O. Don't read fields in
   `initialize`: required getters can raise and other getters still see
   defaults.
2. Faceplate populates fields from arguments and the environment, then runs
   regular actions. It checks required fields, groups and dependencies before
   running [validators](validation.md).
3. `before` hooks run, then `call`. Once `call` starts, Faceplate runs `after`
   in an `ensure`, even if `call` raises.

Declare each hook as often as needed. Within a class, hooks of the same kind run
in declaration order. Across classes, `before` and `on_error` run base first;
`after` runs subclass first. The example reports the target before the service
and finishes the service check before closing the preview.

This order follows **class inheritance**, not the
[subcommand tree](commands.md). Registering a child doesn't wrap it in the
router's hooks. Give commands a shared abstract base like `ReleaseCommand` to
reuse hooks. [Parsing without running](embedding.md) skips all hooks.

## Handle failures at the right stage

| What happens | Which hooks run next |
| --- | --- |
| Dispatch, an early action or construction fails | None |
| Field population, a regular action or validation raises an error | `on_error` only |
| A `before` hook raises an error | `on_error` only, skipping remaining setup and `call` |
| `call` raises an error | `on_error`, then `after` |
| `call` returns any status or raises a sentinel | `after` only |

If setup can fail after acquiring a resource, handle that failure in setup
itself. `after` won't run unless `call` started.

An `on_error` block can take the exception as its one argument. Returning does
not suppress the error. During a parse failure fields may be incomplete, so
avoid assuming required values exist. Faceplate keeps earlier valid arguments
and tries valid environment values for remaining fields without replacing the
original argument error. A malformed short cluster such as `-vZ` with an unknown
`Z`, or `-vv=3` for a count flag, applies none of its leading flags.

## Change the exit result deliberately

`Faceplate::Exit`, `Faceplate::ShowHelp`, `Faceplate::ShowVersion`, and
`Faceplate::EmitArtifact` are control signals under `Faceplate::Sentinel`, not
`Faceplate::Error`. They bypass `on_error`, even for a nonzero `Exit`. Prefer a
typed rescue over a bare `rescue`, which catches sentinels too.

- **From `before`:** a sentinel stops the run before `call`, without `after`.
- **From `on_error`:** a sentinel replaces the original outcome and skips later
  error hooks. `raise Faceplate::ShowHelp.new` reports success (stdout, exit 0).
  Use `raise Faceplate::ShowHelp.new(implicit: true)` to show help on stderr and
  exit 2 instead.
- **From `after`:** following a clean `nil`, `0` or `Faceplate::Exit.new(0)`,
  the first sentinel wins. Remaining cleanup still runs. If a nonzero result,
  error, render request or earlier cleanup sentinel is already pending,
  Faceplate warns on stderr and ignores the new sentinel.

Ordinary exceptions in `after` or `on_error` produce warnings on stderr. Later
hooks still run, and the original result stands.

[Faceplate overview](../README.md) · [Test output and exit codes](testing.md)
