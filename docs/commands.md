# Build a command tree and share flags

Give each verb its own `Faceplate::Command` class. Register it on the
parent with `subcommand`. For `ship publish payments --target prod`,
`Ship` selects `PublishService`. That class reads the service name and
prints the preview.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

class PublishService < Faceplate::Command
  name "publish"
  aliases "pub"
  description "Preview a service deployment"

  argument service : String
  option target : Target = Target::Staging

  def call : Int32?
    stdout.puts "Would publish #{service} to #{target.to_s.downcase}"
    0
  end
end

class Ship < Faceplate::Command
  description "Preview deployments"
  subcommand PublishService, group: "Services"
end

Ship.run
```

`ship pub payments` selects the same command and defaults to staging.
`ship --help` lists the verb, alias, and description under `Services`.
`ship publish --help` shows the child's own arguments and options.

## Name and group verbs

The default verb is the last part of the class name in kebab case:
`Deploy::PublishService` becomes `publish-service`. Choose where to change it:

- On the child, `name "publish"` sets the verb and `aliases "pub", "push"`
  adds alternate spellings wherever the class is registered.
- On the parent, `subcommand PublishService, as: "release", aliases: %w[rel]`
  overrides the verb for that registration. These aliases **add to** the
  child's aliases. The old verb is not automatically an alias.

Keep sibling verbs and aliases unique. Declare child names before registering
children so Faceplate can catch collisions at compile time. Unknown verbs can
produce a spelling suggestion.

A root `name` does not rename the executable. Usage, help, and generated
artifacts default to `File.basename(PROGRAM_NAME)`. Build the binary as
`ship` or pass `program_name: "ship"` when [embedding](embedding.md).

`group: "Services"` organizes the parent's command list in [help](help.md),
Markdown, and [man pages](generators.md). Ungrouped verbs appear first, then
named groups in order of first appearance. This changes neither dispatch nor
[validation](validation.md).

## Decide what runs without a verb

`Ship` above is a **pure router**: it registers children but has no `call`.
Invoking `ship` alone prints implicit help to stderr and exits 2. Explicit
`ship --help` prints to stdout and exits 0. `Ship.parse` without a verb
raises `Faceplate::ParseError` instead of showing help.

Define a zero-argument `call` if the parent should also do something on its
own. A command with children can have options but not positional arguments.
When a child is selected, only that final command (the leaf) runs. A
parent's `call` and [hooks](hooks.md) do not wrap the child.

## Put flags where they work

Faceplate first recognizes an option on the command it follows, then applies
it to the leaf. This has three practical consequences:

- **Child only:** put `--target` after `publish` in the first example.
- **Parent only:** if `Ship` alone defines `--config` and a `call`, then
  `ship --config=local` works, but `ship --config=local publish payments`
  does not. Moving the option after `publish` won't help either.
- **Either side:** declare the same option on every command where you want
  to accept it, including the leaf. Read the value on the leaf.

The spelling must have the same role on both commands: switch, count,
value-taking option, or action. If `-v` counts on the parent but toggles a
switch on the child, put `-v` after the verb to use the child switch.
Keep shared types identical too. Two options can take different types,
but the **leaf's type** parses the value even before the verb. A parent
`String` won't make `hi` valid for a child's `Int32`.

A recognized verb also wins over a pending option value. If `--profile`
is shared, `ship --profile publish payments` leaves `--profile` without a
value. To use the word `publish` as the profile, write
`ship --profile=publish publish payments`.

## Share a flag and hook with a mixin

Use a module's `macro included` to declare fields and hooks together on
otherwise unrelated classes. Here `ship -v publish payments` and
`ship publish -v payments` both run the `before` hook once, on `Publish`.

```crystal
require "faceplate"

module PreviewOutput
  macro included
    option_section "Output" do
      flag verbose, short: "v", description: "Explain the preview"
    end

    before { stderr.puts "Preview only. No changes will be made." if verbose? }
  end
end

enum Target
  Staging
  Prod
end

class Publish < Faceplate::Command
  include PreviewOutput
  argument service : String
  option target : Target = Target::Staging

  def call : Int32?
    stdout.puts "Would publish #{service} to #{target.to_s.downcase}"
    0
  end
end

class Ship < Faceplate::Command
  include PreviewOutput
  subcommand Publish

  def call : Int32?
    raise Faceplate::ShowHelp.new
  end
end

Ship.run
```

`option_section "Output"` gives options and flags a heading in help, docs,
and man pages. The default `Options` section comes first, including builtins,
then named sections in order of first appearance. Sections stay with fields
when mixed in or inherited. They do not share fields by themselves. Keep
positionals outside sections and don't nest sections.

## Use inheritance for a whole subtree

Put common declarations in an abstract base when every subclass needs them.
Fields, getters, groups, hooks, and subcommand registrations pass through
multiple levels of inheritance. Don't redeclare an inherited field. Along the
class hierarchy, `before` and `on_error` run base first; `after` runs subclass
first. Registering a subcommand alone does not create that relationship.

For a smaller set of commands, call a plain Crystal macro in just the classes
that need it. Here every command inherits `-v`, but only `Publish` opts in to
`target_option`.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

macro target_option
  option target : Target = Target::Staging, short: "t"
end

abstract class PreviewCommand < Faceplate::Command
  flag verbose, short: "v"

  def call : Int32?
    raise Faceplate::ShowHelp.new
  end
end

class Publish < PreviewCommand
  target_option
  argument service : String

  def call : Int32?
    stdout.puts "Preview only" if verbose?
    stdout.puts "Would publish #{service} to #{target.to_s.downcase}"
    0
  end
end

class Services < PreviewCommand
  subcommand Publish
end

class Ship < PreviewCommand
  subcommand Services
end

Ship.run
```

Try `ship services -v publish payments --target prod`. The shared flag also
works before `services` or after `publish`.

**Why put `call` on the base?** Pure routers show help before normal field
population, so Faceplate rejects non-builtin fields and regular
[actions](actions.md) on them at compile time. That includes inherited fields
on intermediate routers like `Services`. Give each such router a `call`, or
inherit one as above. Raising `Faceplate::ShowHelp.new` displays help with
`[OPTIONS]` in usage and exits 0 when no child is selected.

[Back to the README](../README.md) · [Arguments and options](arguments.md) ·
[Test a command tree](testing.md)
