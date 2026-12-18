# Generate Markdown and man pages

Add `builtin_docs` and `builtin_man` to expose `--generate-docs` and
`--generate-man`. Both write to stdout. You can also [render strings in
Crystal](#render-strings-in-crystal) without exposing either flag.

## Document a command tree

Save this as `ship.cr`. The [subcommand](commands.md) `publish` takes a
service and an environment, but only prints a release preview.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

abstract class DocumentedCommand < Faceplate::Command
  builtin_docs
  builtin_man
end

class Publish < DocumentedCommand
  description "Preview a release"
  argument service : String, description: "Service to release"
  option target : Target = Target::Staging, description: "Target environment"
  example "ship publish payments --target prod", "Preview the production release"

  def call : Int32?
    stdout.puts "Would publish #{service} to #{target.to_s.downcase}"
    0
  end
end

class Ship < DocumentedCommand
  description "Plan a release"
  version "1.0.0"
  subcommand Publish
end

Ship.run
```

Build the CLI, then generate one file per invocation. Use a fresh directory:
`>` truncates an existing file even if the command fails. Keep stderr separate
and check that generation succeeded before replacing published files.

```sh
crystal build ship.cr -o ship &&
  mkdir reference &&
  ./ship --generate-docs > reference/ship.md &&
  ./ship --generate-man > reference/ship.1 &&
  ./ship publish --generate-man > reference/ship-publish.1
```

The root files cover the whole tree. The last command renders only
`ship publish` as a section 1 man page in roff. Omit the service: generator
flags reject positional arguments and run before construction, validation,
[hooks](hooks.md) and `call`. [Parsing without running](embedding.md) doesn't
render anything or bypass validation.

A root declaration **includes** children in its output but doesn't **enable**
the flags on them. Both classes inherit the flags here because they share an
abstract base. Put the macros on `Ship` alone if you only need the full reference.

Both formats use the command schema, including descriptions, visible fields,
examples and the epilog. [Terminal help](help.md) banners and custom help
formatters don't change these files.

## What gets compiled into the binary?

The built-in flags and subcommands only pull in the renderers you enable.
For example, `builtin_man` alone does not include the Markdown renderer or
shell scripts. This choice applies to the whole executable, including nested
commands and inherited declarations. Calling a generator directly also includes
that generator. Creating `Faceplate::EmitArtifact` yourself with a runtime
kind can pull in every renderer.

The [live completion protocol](completions.md) is separate from script generation.
Declare `completion_protocol` if you distribute scripts separately and need
suggestions without a `--generate-completion` flag.

## Change the flags or add a subcommand

On the abstract base, replace `builtin_docs` with
`builtin_docs flag: "--markdown", short: "-d"` to rename the flag and add a
short form. A short form needs a long flag.

To offer `ship manual`, add one of these declarations **on `Ship`**:

- `builtin_man subcommand: "manual"` keeps `--generate-man` too.
- `builtin_man flag: false, subcommand: "manual"` keeps just the verb.

The verb documents its parent. Don't put it on the shared base: `Publish`
would inherit a subcommand, which can't coexist with its positional `service`.
Use `subcommand: false` to disable an inherited verb from an abstract base.

If several generator flags are active, the first in the command schema wins,
not the first on the command line. Fields inherited from a concrete base come
first. Within one class the order is [shell completion](completions.md), man,
then Markdown. The last value of each flag counts, so appending
`--generate-man=false` cancels an earlier `--generate-man`. Built-in `--help`
and `--version` run as [early actions](actions.md) before generator selection.

## Render strings in Crystal

Pass the command class, not an instance. This standalone example renders the
same preview command for a documentation build without running the CLI:

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

class Publish < Faceplate::Command
  description "Preview a release"
  argument service : String
  option target : Target = Target::Staging

  def call : Int32?
    stdout.puts "Would publish #{service} to #{target.to_s.downcase}"
    0
  end
end

markdown = Faceplate::Generators::Docs.render(
  Publish, command_name: "ship publish", version: "1.0.0"
)
manual = Faceplate::Generators::Man.render(
  Publish, section: 1, command_name: "ship publish", version: "1.0.0"
)
```

`render` defaults to the class's `faceplate_name` and schema version. Pass
`command_name:` for the full invocation path and `version:` for a version
provided by a parent. `Man.render` defaults to `section: 1` and joins path
segments with hyphens for the page name.

The CLI instead uses the invoked binary's basename (or `program_name:`), the
canonical subcommand names and the nearest version along that path. A `name`
on the root class doesn't rename the executable. Use ASCII letters, digits,
`.` or `_` in each name, with `-` allowed after the first character. Separate
path segments with a single space.

See also: [Testing CLI output](testing.md) · [Faceplate README](../README.md)
