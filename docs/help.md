# Customize command help and version output

Start with `description`, `example`, and `epilog` to keep terminal help,
[Markdown and man pages](generators.md) in sync. Override the help template only
when you want a different terminal layout. To rename `--help` or change what the
flag does, see [Actions](actions.md).

## Show how to preview a release

Run `ship --help` to see the examples and the **Release** section, or
`ship --version` to print the version alone. This command customizes the usage
line and leaves the other sections to Faceplate.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

class Ship < Faceplate::Command
  version "1.2.3"
  banner "\e[36mRelease preview\e[0m"
  description "Preview a service deployment."
  argument service : String, description: "Service to deploy"

  option_section "Release" do
    option target : Target = Target::Staging, description: "Deployment environment"
  end

  example "ship api", "Preview the staging release"
  example "ship api --target prod", "Check the production target"
  epilog "No changes are made."

  def self.format_usage(schema, path) : String
    "Usage: #{path.join(' ')} SERVICE [--target staging|prod]"
  end

  def call : Int32?
    stdout.puts "Would deploy #{service} to #{target.to_s.downcase}"
    0
  end
end

Ship.run
```

- Repeat `example` in display order. The invocation must be a nonempty,
  single-line string literal. The description is optional. The examples also
  appear in the Markdown examples section and the man page's `EXAMPLES` section.
- `epilog` follows all sections, becomes a closing paragraph in Markdown and
  appears under `NOTES` in the man page. `banner` appears above the header in
  terminal help only.
- Declare `description`, `epilog` and `banner` once each per class. A subclass
  can replace them. Examples accumulate from base class to subclass.

## Organize the options

`option_section` groups [options and flags](arguments.md) in help, Markdown and
man pages. The default **Options** section comes first when present, including
visible actions such as `--help` and `--version`. Named sections follow in order
of first appearance. Inherited and mixed-in options keep their section labels.

Choose a distinct literal heading, not a standard section name such as `Options`
or `Arguments`. Don't nest sections or put positional arguments or actions
inside them. Sections only change presentation. Use [groups](validation.md) for
constraints and [command groups](commands.md) to organize verbs.

## Change the help template

The template consists of class methods that return text rather than printing it.
`Ship.format_help` renders a standalone page with the class's own schema and
name. During a run, Faceplate passes the resolved schema, the display program
name and canonical verbs in `path`, and the nearest version where applicable.
Use `path.join(' ')` instead of hardcoding the invocation.

- Override `self.format_help(schema, path, version = nil) : String` to replace
  the whole page, including implicit router help and help requested through the
  built-in `help` verb.
- Override `format_header(schema, path, version = nil)` or
  `format_usage(schema, path)` to replace just that text. Return a `String`
  **without a trailing newline**. The template supplies the separators.
- The other methods take `(schema, path)` and return `String?`: `format_banner`,
  `format_description`, `format_arguments`, `format_options`, `format_groups`,
  `format_commands`, `format_examples` and `format_epilog`. Return `nil` to omit
  a section. End list sections and the epilog with a newline.

These overrides change terminal help only. The generators read the schema
directly.

## Supply dynamic text and versions

For localized text, use a constant or a runtime lookup for `description`,
field, action and example descriptions, `epilog`, or `banner`. Names resolve
in the module or class where you declare them, even for inherited fields. For example,
`description ENV.fetch("SHIP_SUMMARY", "Preview a release.")` lets a packager
supply the summary. Faceplate resolves these expressions when it first builds
the command's schema and caches the result. Choose the locale before that first
use. Blank results count as absent.

Use trusted text. Faceplate checks literals for unsupported control characters
at compile time but preserves runtime prose in free-form text. Single-line
contexts such as Markdown table cells, completion descriptions, man page headers
and the version in the terminal header collapse runs of control characters to
spaces.

`version` accepts a nonempty string expression, including `version VERSION`
when the application defines a `VERSION` constant. Versions cannot contain
control characters, double quotes or backslashes. Faceplate checks literals
at compile time and computed strings when the schema is built.

Alternatively, `version :auto` runs `shards version` at compile time against
the first readable `shard.yml`, starting in the build directory. Build from
the application root with `shards` installed.

Use `default_desc: ".env"` to describe a computed default such as
`Path[".env"]` or `default_desc: false` to hide a sensitive default. This
only changes the displayed text. Showing help doesn't run initializers to
find defaults. For enum options, `value_name: "SCOPE"` replaces the list
of choices in the placeholder without changing validation or completion.

Help and `--version` use the closest nonblank version on the command path,
starting at the selected command and working back toward the root. With none
set, the header omits the version and `--version` prints `unknown`.

## Control terminal color

Faceplate enables color only when the destination is a TTY and `NO_COLOR` is
unset or empty. It checks stdout for normal help and stderr when a router
requires a missing subcommand. The default banner renderer strips ANSI sequences when color is
off, including when output is piped or [captured in tests](testing.md). Keep
ANSI styling in the banner, not in ordinary prose.

Direct `format_help` calls use the current `Colorize.enabled` setting. The
runtime changes this process-wide setting temporarily and restores it on return.
[Embedding hosts](embedding.md) should serialize concurrent runs.

[Faceplate overview](../README.md)
