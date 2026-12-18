require "../spec_helper"

private def reachable_artifacts(snippet : String)
  source = <<-CRYSTAL
    require "./src/faceplate"
    module Faceplate::CompletionEngine
      def handle(app : Command.class, args : Array(String), stdout : IO, env : Hash(String, String) = ENV.to_h, program_name : String? = nil) : Int32
        {% puts "reachable:protocol" %}
        previous_def
      end
    end
    module Faceplate::Generators::Completion
      def generate(shell : String, root : Command.class, command_name : String? = nil) : String
        {% puts "reachable:completion" %}
        previous_def
      end
    end
    module Faceplate::Generators::Docs
      def render(root : Command.class, command_name : String? = nil, version : String? = nil) : String
        {% puts "reachable:docs" %}
        previous_def
      end
    end
    module Faceplate::Generators::Man
      def render(root : Command.class, section : Int32 = 1, command_name : String? = nil, version : String? = nil) : String
        {% puts "reachable:man" %}
        previous_def
      end
    end
    #{snippet}
    App.run
    CRYSTAL
  output = IO::Memory.new
  status = Process.run(
    "crystal", ["build", "--threads", "2", "--no-debug", "--no-codegen", "--stdin-filename", "artifact_probe.cr"],
    chdir: File.expand_path("../..", __DIR__), input: IO::Memory.new(source), output: output, error: output,
  )
  status.success?.should be_true, output.to_s
  output.to_s.lines.select(&.starts_with?("reachable:")).map(&.lchop("reachable:")).uniq!.sort!
end

private class ManualArtifactApp < Faceplate::Command
  argument artifact : String

  def call : Int32?
    raise Faceplate::EmitArtifact.new(Faceplate::EmitArtifact::Kind.parse(artifact), "bash")
  end
end

describe "artifact renderer reachability" do
  it "keeps unused and disabled generators out of ordinary commands" do
    reachable_artifacts(<<-CRYSTAL).should be_empty
      class App < Faceplate::Command
        builtin_man flag: false
      end
      CRYSTAL
  end

  it "retains only a nested command's inherited generator flag" do
    reachable_artifacts(<<-CRYSTAL).should eq %w[docs]
      abstract class Base < Faceplate::Command
        builtin_docs
      end
      class Leaf < Base
      end
      class App < Faceplate::Command
        subcommand Leaf
      end
      CRYSTAL
  end

  it "retains a subcommand-only generator without pulling in the other renderers" do
    reachable_artifacts(<<-CRYSTAL).should eq %w[completion protocol]
      class App < Faceplate::Command
        builtin_completion flag: false, subcommand: "complete"
      end
      CRYSTAL
  end

  it "can include the callback protocol without a script generator" do
    reachable_artifacts(<<-CRYSTAL).should eq %w[protocol]
      class App < Faceplate::Command
        completion_protocol
      end
      CRYSTAL
  end

  it "enables the protocol for a callback declared on a child" do
    reachable_artifacts(<<-CRYSTAL).should eq %w[protocol]
      class Leaf < Faceplate::Command
        option input : String? do
          completion { |current| [current] }
        end
      end
      class App < Faceplate::Command
        subcommand Leaf
      end
      CRYSTAL
  end

  it "retains an explicitly called renderer without any generator declarations" do
    reachable_artifacts(<<-CRYSTAL).should eq %w[man]
      class App < Faceplate::Command
      end
      puts Faceplate::Generators::Man.render(App)
      CRYSTAL
  end

  it "renders manually raised signals with no builtin declarations" do
    {"completion" => "complete -F", "man" => ".TH ", "markdown" => "# app"}.each do |kind, marker|
      result = Faceplate::TestRunner.run(ManualArtifactApp, [kind], program_name: "app")
      result.success?.should be_true, result.stderr
      result.stdout.should contain marker
    end
  end
end
