require "../spec_helper"

module PassthroughSpec
  class Wrap < Faceplate::Command
    flag trace, short: "t"
    option profile : String?
    argument args : Array(String), passthrough: true

    def call : Int32?
      stdout.puts args.join('|')
      0
    end
  end

  class Remote < Faceplate::Command
    argument host : String
    flag trace, short: "t"
    argument args : Array(String), passthrough: true do
      completion do |current, ctx|
        ["#{ctx.positionals.join('|')}|#{current}"]
      end
    end

    def call : Int32?
      stdout.puts args.join('|')
      0
    end
  end

  class Execute < Faceplate::Command
    option file : Path?, short: "f"
    argument command : String, passthrough: true
    argument args : Array(String)

    def call : Int32?
      stdout.puts "#{command}:#{args.join('|')}"
      0
    end
  end

  abstract class Connect < Faceplate::Command
    argument host : String
    argument port : UInt16 do
      passthrough true
    end
  end

  class Send < Connect
    flag trace
    argument data : Array(String)
  end

  class Root < Faceplate::Command
    builtin_completion
    subcommand Execute
    subcommand Remote, aliases: %w[r]
    subcommand Wrap
  end

  class Ordinary < Faceplate::Command
    flag trace
    argument args : Array(String)
  end
end

describe "passthrough arguments" do
  it "exposes the forwarding boundary in the schema as a positional index" do
    schema = PassthroughSpec::Remote.schema
    schema.passthrough_index.should eq 1
    schema.arguments.last.passthrough?.should be_true
    PassthroughSpec::Ordinary.schema.passthrough_index.should be_nil
  end

  it "keeps a required command and forwards the very next flag without a separator" do
    app = PassthroughSpec::Execute
    app.schema.passthrough_index.should eq 0
    app.format_help.should contain "<COMMAND> [ARGS...]"
    expect_raises(Faceplate::ParseError, /missing required argument/) { app.parse(%w[-f env]) }
    expect_raises(Faceplate::ParseError, /unknown option/) { app.parse(%w[--unknown ls]) }
    app.parse(%w[ls]).args.should be_empty
    app.parse(%w[ls -la]).args.should eq %w[-la]
    parsed = app.parse(%w[-f env grep -f pats.txt --help -- --version])
    parsed.file.should eq Path["env"]
    parsed.command.should eq "grep"
    parsed.args.should eq %w[-f pats.txt --help -- --version]
    parsed.source_of(:args).argv?.should be_true
    app.parse(%w[-- -special -- -f]).command.should eq "-special"
    app.parse(%w[ls -- -la]).args.should eq %w[-- -la]
  end

  it "honors inherited scalar boundaries, type conversion and ordinary preceding positionals" do
    app = PassthroughSpec::Send
    app.schema.passthrough_index.should eq 1
    parsed = app.parse(%w[example --trace 443 --trace -- -x])
    parsed.trace?.should be_true
    parsed.port.should eq 443_u16
    parsed.data.should eq %w[--trace -- -x]
    expect_raises(Faceplate::ParseError) { app.parse(%w[example invalid -x]) }
  end

  it "stops early actions and wrapper completions at the scalar boundary" do
    app = PassthroughSpec::Root
    result = Faceplate::TestRunner.run(app, %w[execute ls --help -la])
    result.exit_code.should eq 0
    result.stdout.should eq "ls:--help|-la\n"
    Faceplate::TestRunner.run(app, %w[__faceplate_complete -- execute --]).stdout.should contain "--file"
    Faceplate::TestRunner.run(app, %w[__faceplate_complete -- execute ls --]).stdout.should be_empty
  end

  it "stops recognizing options at the first forwarded value, not an option value" do
    parsed = PassthroughSpec::Wrap.parse(%w[--profile prod tool --trace -t --new -- --help --profile=dev])
    parsed.profile.should eq "prod"
    parsed.trace?.should be_false
    parsed.args.should eq %w[tool --trace -t --new -- --help --profile=dev]
    PassthroughSpec::Wrap.parse(%w[--trace]).args.should be_empty
  end

  it "still recognizes wrapper flags between an ordinary positional and the first forwarded value" do
    parsed = PassthroughSpec::Root.parse(%w[r host -t tool --help -- --child]).as(PassthroughSpec::Remote)
    parsed.host.should eq "host"
    parsed.trace?.should be_true
    parsed.args.should eq %w[tool --help -- --child]
  end

  it "allows an explicit terminator before a flag-shaped first value" do
    parsed = PassthroughSpec::Wrap.parse(%w[--profile -- -- --trace -- --help])
    parsed.profile.should eq "--"
    parsed.trace?.should be_false
    parsed.args.should eq %w[--trace -- --help]
  end

  it "rejects unknown flags before forwarding begins" do
    expect_raises(Faceplate::ParseError, /unknown option/) do
      PassthroughSpec::Remote.parse(%w[host --unknown tool --help])
    end
    result = Faceplate::TestRunner.run(PassthroughSpec::Wrap, %w[--unknown tool --help])
    result.exit_code.should eq 2
    result.stderr.should contain "--unknown"
  end

  it "does not run early actions or drop separators while forwarding" do
    result = Faceplate::TestRunner.run(PassthroughSpec::Root, %w[r host tool --help -- --trace --unknown])
    result.exit_code.should eq 0
    result.stdout.should eq "tool|--help|--|--trace|--unknown\n"
    help = Faceplate::TestRunner.run(PassthroughSpec::Remote, %w[host --help])
    help.stdout.should contain "--trace"
  end

  it "only suggests wrapper flags before forwarding begins" do
    app = PassthroughSpec::Root
    Faceplate::TestRunner.run(app, %w[__faceplate_complete -- r host --]).stdout.should contain "--trace"
    Faceplate::TestRunner.run(app, %w[__faceplate_complete -- wrap tool --]).stdout.should be_empty
    result = Faceplate::TestRunner.run(app, %w[__faceplate_complete -- r host tool -- --help --tr])
    result.stdout.lines.should eq ["host|tool|--|--help|--tr"]
    result = Faceplate::TestRunner.run(app, %w[__faceplate_complete -- r host -- --tr])
    result.stdout.lines.should eq ["host|--tr"]
  end

  it "does not change ordinary variadic arguments" do
    parsed = PassthroughSpec::Ordinary.parse(%w[tool --trace -- rest])
    parsed.trace?.should be_true
    parsed.args.should eq %w[tool rest]
  end
end
