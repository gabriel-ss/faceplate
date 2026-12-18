# Add shell completions to your CLI

Declare `builtin_completion` on the root command to add `--generate-completion`.
One script covers the whole [command tree](commands.md). The shell asks the
binary for suggestions as you type, so changing the list of services doesn't
require regenerating the script.

`builtin_completion` or a custom `completion` callback automatically includes
support for the shell's `__faceplate_complete` requests in the executable.
If you generate scripts separately and only need static suggestions, put
`completion_protocol` in the root command to handle requests without adding
a script generator.

## Suggest services and environments

Save this as `ship.cr`. The enum supplies `staging` and `prod` automatically.
The positional `service` gets its suggestions from `SHIP_SERVICES`, or from
`SHIP_PROD_SERVICES` when the user supplies `--target prod`.

```crystal
require "faceplate"

enum Target
  Staging
  Prod
end

class Publish < Faceplate::Command
  description "Preview a release"
  option target : Target = Target::Staging, short: "t"

  argument service : String do
    completion do |current, ctx|
      key = ctx.option(:target) == "prod" ? "SHIP_PROD_SERVICES" : "SHIP_SERVICES"
      services = ctx.env.fetch(key, "payments,worker").split(',')
      services.select(&.starts_with?(current))
    end
  end

  def call : Int32?
    stdout.puts "Would publish #{service} to #{target.to_s.downcase}"
    0
  end
end

class Ship < Faceplate::Command
  builtin_completion
  subcommand Publish
end

Ship.run
```

Build the binary and put it on your `PATH` as `ship`. The script registers the
invoked binary's name, not a root-level `name` declaration.

```sh
crystal build ship.cr -o ship
```

## Load the script in your shell

Run the snippet for your shell to try it now. For future sessions, put it in
the indicated startup file after configuring `PATH`. Only load scripts from a
binary you trust.

### Bash 4.4 or later

In `~/.bashrc`:

```bash
source <(ship --generate-completion bash)
```

### Zsh

In `~/.zshrc`, load the script after `compinit`. Skip the first two lines if
your shell configuration already initializes completion.

```zsh
autoload -Uz compinit
compinit
source <(ship --generate-completion zsh)
```

### Fish

In the interactive section of `~/.config/fish/config.fish`:

```fish
ship --generate-completion fish | source
```

Fish needs support for `commandline --tokens-expanded`. Older versions without
it return no suggestions.

Press Tab after `ship publish pay` to complete `payments`, or after
`ship publish payments --target=p` to complete `prod`.

## Choose what to suggest

- Faceplate offers subcommands and aliases, visible [options](arguments.md),
  negated spellings and [action flags](actions.md). After `--`, it suggests
  only positional values. Hidden fields don't contribute candidates.
- Enum options and arguments offer their choices. For `Path` fields, the shell
  handles filenames for separate values and `=` forms. A `completion` block
  replaces that file lookup. Hash fields need a callback for complete
  `key=value` suggestions, even when the value type is an enum or `Path`.
- Use `completion` on an option or argument. `current` is the partial value
  (possibly empty), without the option prefix. Return an `Array(String)` of
  whole values, not just the missing suffix. Faceplate drops empty strings and
  values containing control characters. An empty array falls back to enum
  choices when available.

Suggestions don't restrict what users can type. Use [validation](validation.md)
if the service must be in the list.

## Use earlier words in a callback

The second block argument is an optional `Faceplate::CompletionContext`.
For `ship publish -tprod pay`, `current` is `"pay"` and `ctx.option(:target)`
is `"prod"`. You can still use `|current|` or omit block arguments entirely.

- `ctx.argv` contains preceding words, here `["publish", "-tprod"]`, never
  the word being completed. `ctx.positionals` excludes verbs, options,
  option values and the `--` terminator.
- `ctx.option(:target)` returns the last raw value or `nil`;
  `ctx.options("target")` returns all values in order. Use the declared
  field name as a symbol or string, even for aliases and short forms.
- `ctx.provided?(:verbose)` detects explicit command-line input, including
  bare switches. Defaults and environment values don't count.
- `ctx.command_path` gives the program name and canonical verbs, `ctx.schema`
  describes the selected command, and `ctx.env` is the supplied environment.

Input can be incomplete or invalid. Faceplate doesn't convert values, run
validators or fill in defaults for completion.

## Diagnose missing suggestions

Every request starts the binary, sometimes more than once. Keep startup and
callbacks fast, avoid network requests, and leave stdout for candidates.
Completion runs before command construction, without [hooks](hooks.md) or `call`.

The scripts suppress stderr, and Faceplate normally swallows callback errors.
To surface exceptions, run the request directly with `FACEPLATE_COMPLETE_DEBUG`
set to a nonempty value. Pass the words after `ship` following `--`, ending
with the partial word or `''` for a new word:

```sh
FACEPLATE_COMPLETE_DEBUG=1 SHIP_SERVICES=api,assets ship __faceplate_complete -- publish a
```

See also: [Markdown and man pages](generators.md) · [Faceplate README](../README.md)
