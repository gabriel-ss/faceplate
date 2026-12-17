# Validate inputs before a command runs

Use a `group` to check which fields the user selected, `requires:` when
one option needs another, and `validate` to check a typed value. All three
run before `call`, so the command can concentrate on printing the preview.

## Require exactly one target

For `ship publish payments`, ask the user to pick `--staging` or `--prod`.
Allow a release tag on its own, but require a tag when the user pins a commit.

```crystal
require "faceplate"

class Publish < Faceplate::Command
  argument service : String

  group :target, require: :exactly_one do
    flag staging
    flag prod
  end

  option tag : String?
  option commit : String?, requires: "tag"

  def call : Int32?
    target = prod? ? "prod" : "staging"
    stdout.puts "Would publish #{service} to #{target}"
    stdout.puts "Tag: #{tag}" if tag
    stdout.puts "Commit: #{commit}" if commit
    0
  end
end

class Ship < Faceplate::Command
  subcommand Publish
end

Ship.run
```

`ship publish payments --staging` passes. Supplying both targets or neither
fails the group check. The error names the group, lists its choices, and
reports which ones were set.

| `require:` mode | Valid selections | Example |
| --- | --- | --- |
| `:at_most_one` | None or one | Pick a tag or a branch, or use the default revision. |
| `:exactly_one` | One | Pick staging or prod. |
| `:at_least_one` | One or more | Pick at least one region for the preview. |
| `:together` | None or all | Supply a rollout start and end time as a pair. |

Give the group a unique symbol or string literal. Declare visible, optional
fields inside it: flags, nilable or defaulted scalars, or collections. An
optional positional can participate too. A helper macro that declares fields
inside the block enrolls them just like inline declarations.

Don't nest groups or reuse a group name from a base class. Faceplate rejects
required or hidden members, actions, and subcommands inside groups at
compile time. For headings without constraints, use
[option sections or command groups](commands.md).

## Make one option depend on another

`requires: "tag"` applies only when `commit` is active. In the example,
`--prod --tag v1` and `--prod --tag v1 --commit abc` are valid, but
`--prod --commit abc` is not. Use `:together` instead if neither field
should work alone.

Use the declared Crystal field name, not `--tag`, a `long:` override, or
an alias. To require **all** of several fields, pass an array such as
`requires: %w[tag region]`. In block form, use `requires "tag"`.
Only options and flags can declare dependencies. Unknown fields and
self-dependencies are compile errors.

### What counts as active?

Groups and both sides of `requires:` use the same rule. Only values supplied
by argv or a bound environment variable count. Defaults never count, even
if a switch defaults to true.

- A switch must be true. `--prod=false` does not select prod.
- A count must be greater than zero.
- Other supplied values count even if they are `0`, an empty string, or
  equal to the default. A `Bool?` takes a value, so an explicit false counts.

To check whether a user explicitly turned something off, use
[`provided?` or `source_of`](arguments.md#check-where-a-value-came-from)
in a validator. For example,
`--prod=false` makes `provided?(:prod)` true even though `prod?` is false.

## Check a value against another field

Use a field's `validate` block for rules that depend on the actual values.
Here every preview needs at least one replica, and prod needs at least two.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

class Publish < Faceplate::Command
  argument service : String do
    validate { |name| !name.blank? || "enter a service name" }
  end

  option target : Target = Target::Staging
  option replicas : Int32 = 2, env: "SHIP_REPLICAS" do
    validate do |count|
      minimum = target.prod? ? 2 : 1
      count >= minimum || "use at least #{minimum} replicas for #{target.to_s.downcase}"
    end
  end

  def call : Int32?
    stdout.puts "Would publish #{service} to #{target.to_s.downcase} with #{replicas} replicas"
    0
  end
end

class Ship < Faceplate::Command
  subcommand Publish
end

Ship.run
```

`ship publish payments --target prod --replicas 1` fails on `--replicas`.
The block runs on the command instance, so it can read `target` regardless
of the order the user typed the options.

Declare at most one `validate` block per field. It receives the final typed
value, including defaults, `nil` for an omitted field like `tag`, or the **whole**
collection for a repeated field. Handle `nil` explicitly if omission is
valid. Without a block parameter, the implicit name is `value`; use an
explicit parameter if another field is named `value`.

- Return `true` or `nil` to accept the value.
- Return `false` for a generic validation failure.
- Return a `String` for a specific error. Faceplate supplies the field label,
  using the configured long option or positional placeholder. You don't need
  to repeat it in the message.

## Know which error appears first

Once argv and environment values parse successfully, Faceplate checks:

1. Required options and arguments.
2. Constraint groups, in declaration order.
3. `requires:` dependencies, in field order and then in the order listed.
4. Field validators, in declaration order.

The first failure stops validation. Inherited groups and validators run
before those declared on the subclass, within their respective steps.
For example, forgetting the service name in the first command reports the
missing argument before it asks for a target.

With `.run`, early [actions](actions.md) can stop execution before
construction. Regular actions run after field population but before the
checks above. A validation failure normally prints to stderr and exits 2.
`on_error` can handle the failure, but `before`, `call`, and `after` never
run. See [hooks](hooks.md) for how to change error handling.

With [`.parse`](embedding.md), invalid input raises `Faceplate::ParseError`
without printing or exiting. Actions and hooks don't run, but validators do.
Keep them free of side effects so callers can safely inspect a preview.

[Back to the README](../README.md) · [Test success and failure cases](testing.md)
