# Test a CLI without starting a subprocess

Use `.parse` when you only need to check values. Use
`Faceplate::TestRunner.run` when you care about what someone at a terminal
would see: output, diagnostics, or an exit status. Both let you pass arguments
and an environment directly.

## Exercise the whole command

Save this as `spec/ship_spec.cr` in a project with Faceplate installed, then
run `crystal spec spec/ship_spec.cr`. In a real project, require your command
class instead of defining it in the spec. Keep `Ship.run` in a separate
executable, as in the [quick start](../README.md#quick-start).

```crystal
require "spec"
require "faceplate"

class Ship < Faceplate::Command
  argument service : String
  option replicas : Int32 = 1, env: "REPLICAS" do
    validate { |count| count > 0 || "replicas must be positive" }
  end
  flag confirm

  def call : Int32?
    if confirm? && stdin.gets != "yes"
      raise Faceplate::Exit.new(3, "Preview cancelled")
    end
    stdout.puts "#{service}: #{replicas} replicas"
    0
  end
end

describe Ship do
  it "uses the flag instead of an invalid environment value" do
    result = Faceplate::TestRunner.run(Ship, %w[api --replicas 2 --confirm],
      env: {"REPLICAS" => "invalid"}, stdin: IO::Memory.new("yes\n"))
    result.success?.should be_true
    result.stdout.should eq "api: 2 replicas\n"
    result.stderr.should be_empty
  end

  it "separates input errors from a cancelled preview" do
    invalid = Faceplate::TestRunner.run(Ship, %w[api --replicas 0])
    invalid.exit_code.should eq 2
    invalid.stderr.should contain "replicas must be positive"
    invalid.stdout.should be_empty

    cancelled = Faceplate::TestRunner.run(Ship, %w[api --confirm],
      stdin: IO::Memory.new("no\n"))
    cancelled.exit_code.should eq 3
    cancelled.stderr.should eq "Preview cancelled\n"
  end

  it "uses the installed name in help" do
    result = Faceplate::TestRunner.run(Ship, ["--help"], program_name: "ship-dev")
    result.stdout.should contain "Usage: ship-dev"
  end
end
```

`run` returns a `Faceplate::TestRunner::Result`. `stdout` and `stderr` are
strings, including any trailing newlines. `success?` means `exit_code == 0`.
See [exit codes](embedding.md#interpret-an-exit-code) for the standard statuses.

## Check parsing separately

To test a declaration rather than the handler, inspect the returned command
and use `expect_raises` for rejected input. This example is independent of
the previous one.

```crystal
require "spec"
require "faceplate"

class PreviewOptions < Faceplate::Command
  option replicas : Int32 = 1, env: "REPLICAS"
end

it "distinguishes an explicit value from the default" do
  plan = PreviewOptions.parse([] of String, env: {"REPLICAS" => "1"})
  plan.replicas.should eq 1
  plan.source_of(:replicas).env?.should be_true
  expect_raises(Faceplate::ParseError) do
    PreviewOptions.parse(["--replicas=invalid"])
  end
end
```

## Keep tests independent

- `TestRunner` defaults to empty arguments, an empty environment and an empty
  input stream. Unlike `.parse`, it won't pick up a developer's exported
  variables. Pass `env: {} of String => String` to `.parse` for the same isolation.
- Use the instance's `stdin`, `stdout` and `stderr` or the streams on an
  [early action's context](actions.md). `STDOUT`, `STDERR`, top-level `puts`
  and writes from `initialize` bypass capture. I/O is injected after `new`.
- The program name defaults to the command's `faceplate_name`, not the spec
  binary's filename. Override it when testing usage, help or generated pages.
- `TestRunner` runs real handlers and [hooks](hooks.md). It doesn't sandbox
  files, network requests or direct calls to `exit`. Return a status or raise
  `Faceplate::Exit` instead. For custom output streams, use
  [`Runtime.run`](embedding.md#run-the-handler-and-keep-control-of-the-process).
