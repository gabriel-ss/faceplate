require "../spec_helper"

module CompletionContextSpec
  class Publish < Faceplate::Command
    option input : String?, short: "i", aliases: %w[source], env: "APP_INPUT" do
      validate { raise "must not validate during completion" }
    end
    option tag : Array(String), short: "t", aliases: %w[label] do
      completion { ["#{current}-tag"] }
    end
    option port : Int32 = 80
    option route : String? do
      completion do |_, ctx|
        [ctx.command_path.join(' '), ctx.schema.command_name, ctx.argv.join(' ')]
      end
    end
    flag verbose, short: "v", negation: "no-verbose"
    option output : String?, short: "o", aliases: %w[dest] do
      completion do |partial, context|
        ["#{partial}:#{context.option(:input)}:#{context.options("tag").join(',')}:#{context.provided?(:verbose)}"]
      end
    end
    argument service : String
    argument items : Array(String) do
      completion do |current, ctx|
        [
          "current=#{current}",
          "argv=#{ctx.argv.join('|')}",
          "positionals=#{ctx.positionals.join('|')}",
          "command=#{ctx.command_path.join(' ')}",
          "schema=#{ctx.schema.command_name}",
          "env=#{ctx.env["APP_INPUT"]?}",
          "input=#{ctx.option("input")}",
          "port=#{ctx.option(:port)}",
          "provided=#{ctx.provided?("input")},#{ctx.provided?(:service)},#{ctx.provided?(:items)}",
        ]
      end
    end
  end

  class Root < Faceplate::Command
    name "ship"
    builtin_completion
    option config : String?, long: "input"
    subcommand Publish, as: "release", aliases: %w[r]

    def call : Int32?
      0
    end
  end
end

private def complete_context(argv : Array(String))
  result = Faceplate::TestRunner.run(CompletionContextSpec::Root, %w[__faceplate_complete --] + argv,
    env: {"FACEPLATE_COMPLETE_DEBUG" => "1", "APP_INPUT" => "injected"})
  result.exit_code.should eq 0
  result.stdout.lines
end

describe Faceplate::CompletionContext do
  it "uses the last raw option and all repeated values across aliases, clusters and attached forms" do
    prior = %w[r --input first --source=second -ifinal --label red -vtblue -t=green --tag=]
    complete_context(prior + %w[--output pa]).should eq ["pa:final:red,blue,green,:true"]
    complete_context(prior + %w[--dest=pa]).should eq ["--dest=pa:final:red,blue,green,:true"]
    complete_context(prior + %w[-o=pa]).should eq ["-o=pa:final:red,blue,green,:true"]
  end

  it "excludes the entire current word and observes explicit switches even when negated" do
    complete_context(%w[r -vopa]).should eq ["-vopa:::false"]
    complete_context(%w[r --no-verbose --output] + [""]).should eq [":::true"]
  end

  it "separates prior argv, canonical command path, positionals and the injected environment" do
    complete_context(%w[r api -- --port=9000 pa]).should eq [
      "current=pa", "argv=r|api|--|--port=9000", "positionals=api|--port=9000",
      "command=ship release", "schema=publish", "env=injected", "input=", "port=", "provided=false,true,true",
    ]
  end

  it "reports the supplied program name and selected leaf when an option awaits a value" do
    result = Faceplate::TestRunner.run(CompletionContextSpec::Root, %w[__faceplate_complete -- r --route pa],
      program_name: "deployer")
    result.stdout.lines.should eq ["deployer release", "publish", "r --route"]
  end

  it "uses leaf field names for shared options and tolerates incomplete and malformed input" do
    lines = complete_context(%w[--input parent r --unknown --port=oops -x api pa])
    lines.should contain "positionals=api"
    lines.should contain "input=parent"
    lines.should contain "port=oops"
    lines.should contain "provided=true,true,false"
    complete_context(%w[--input r --output pa]).should eq ["pa:::false"]
  end

  it "keeps the implicit current binding when a callback declares no arguments" do
    complete_context(%w[r --label=blue]).should eq ["--label=blue-tag"]
  end

  it "supplies an empty context for direct two-argument dispatch" do
    result = CompletionContextSpec::Publish.__faceplate_complete("items", "pa")
    result.should eq [
      "current=pa", "argv=", "positionals=", "command=publish", "schema=publish", "env=",
      "input=", "port=", "provided=false,false,false",
    ]
  end
end
