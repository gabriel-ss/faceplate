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

  class Root < Faceplate::Command
    builtin_completion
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
