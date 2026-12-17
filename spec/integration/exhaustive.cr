require "../../src/faceplate"

macro define_shared_flags
  option verbosity : Int32 = 0, short: "v", accumulate: true,
    description: "Verbosity (-v, -vv, -vvv)"
end

module Exhaustive
  enum Mode
    Quick
    Thorough
  end

  enum Format
    Text
    Json
  end

  struct Coord
    include Faceplate::Parsable

    getter lat : Float64
    getter lon : Float64

    def initialize(@lat : Float64, @lon : Float64)
    end

    def self.parse(raw : String) : self
      parts = raw.split(',', 2)
      raise Faceplate::ParseError.new("expected `lat,lon`, got #{raw.inspect}") if parts.size != 2
      new(parts[0].to_f, parts[1].to_f)
    end

    def to_s(io : IO) : Nil
      io << lat << ',' << lon
    end
  end

  class Run < Faceplate::Command
    description "Run a task - exercises every built-in type"

    define_shared_flags

    option count : Int32 = 1, short: "n", env: "COUNT" do
      description "Iteration count (1-100)"
      validate { |v| (1..100).includes?(v) || "count must be 1-100, got #{v}" }
    end

    option attempts : UInt32 = 3, description: "Attempts before giving up"
    option ratio : Float64 = 0.5, short: "r", description: "A floating ratio"
    option label : String?, short: "l", description: "Optional label"
    option output : Path = Path.new("./out"), short: "o", description: "Output directory"
    option endpoint : URI?, description: "Service endpoint"
    option started_at : Time?, description: "RFC3339 start time"
    option timeout : Time::Span = 30.seconds, description: "Operation timeout"
    option mode : Mode = Mode::Quick, short: "m", description: "Run mode"
    option origin : Coord?, description: "Geographic origin (lat,lon)"

    option tag : String = "default" do
      short "tT"
      env "TAG"
      aliases ["label-tag"]
      description "Tag to attach to the run"
    end

    option labels : Array(String) = ["default-label"], short: "L",
      description: "Repeatable labels"

    option headers : Hash(String, String), short: "H",
      description: "HTTP-style key=value headers" do
      completion do |current|
        %w[Accept= Authorization= Content-Type=].select(&.starts_with?(current))
      end
    end

    argument name : String do
      description "Task name (non-empty)"
      validate { |v| v.size > 0 }
      completion do |current|
        %w[task1 task2 task3 task-deploy task-rollback].select(&.starts_with?(current))
      end
    end

    argument extras : Array(Path), description: "Extra paths"

    flag dry_run, short: "d", description: "Plan without executing"

    option color : Bool = true, negation: "no-color", description: "ANSI colors"

    option preset : String? do
      description "Build preset (dynamic completion)"
      completion do |current|
        presets = %w[debug release minimal-debug full-release]
        presets << "café-release" unless current.empty?
        presets.select(&.starts_with?(current))
      end
    end

    option internal_flag : String?, hidden: true, description: "Internal-use only"

    option tag_name : String?, value_name: "name", description: "Tag name"

    before do
      stdout.puts "before: starting run for #{name}" if verbosity > 0
      stdout.puts "before: VERY verbose mode" if verbosity >= 2
    end

    after do
      stdout.puts "after: run for #{name} done" if verbosity > 0
    end

    on_error do |err|
      stderr.puts "on_error: #{err.class}: #{err.message}"
    end

    def call : Int32?
      stdout.puts "name=#{name} count=#{count} ratio=#{ratio} tag=#{tag}"
      stdout.puts "mode=#{mode} dry_run=#{dry_run?} output=#{output}"
      stdout.puts "label=#{label.inspect} endpoint=#{endpoint.inspect}"
      stdout.puts "started_at=#{started_at.inspect} timeout=#{timeout}"
      stdout.puts "origin=#{origin.inspect} attempts=#{attempts}"
      stdout.puts "labels=#{labels.inspect} headers=#{headers.inspect}"
      stdout.puts "extras=#{extras.map(&.to_s).inspect}"
      stdout.puts "color=#{color?}"
      0
    end
  end

  class Validate < Faceplate::Command
    description "Validate - exercises every constraint group"

    define_shared_flags

    group :auth, require: :exactly_one do
      option token : String?, description: "Auth token"
      option api_key : String?, description: "API key"
    end

    group :checks, require: :at_least_one do
      flag check_syntax, description: "Lint syntax"
      flag check_types, description: "Lint types"
      flag check_style, description: "Lint style"
    end

    group :strictness, require: :at_most_one do
      flag strict, description: "Strict mode"
      flag permissive, description: "Permissive mode"
    end

    group :endpoint, require: :together do
      option host : String?, description: "Validator host"
      option port : Int32?, description: "Validator port"
    end

    option timeout : Int32?, description: "Connection timeout (ms)", requires: "host"

    def call : Int32?
      stdout.puts "validate ok auth=#{token.inspect}/#{api_key.inspect}"
      stdout.puts "checks=#{check_syntax?},#{check_types?},#{check_style?}"
      stdout.puts "strict=#{strict?} permissive=#{permissive?}"
      stdout.puts "host=#{host.inspect} port=#{port.inspect} timeout=#{timeout.inspect}"
      0
    end
  end

  class DbMigrate < Faceplate::Command
    name "migrate"
    description "Run pending migrations"

    define_shared_flags

    option steps : Int32?, short: "n", description: "Step count"
    flag dry_run, description: "Plan only"

    def call : Int32?
      stdout.puts "migrate steps=#{steps.inspect} dry_run=#{dry_run?}"
      0
    end
  end

  class DbStatus < Faceplate::Command
    description "Show DB status"
    aliases "stat"

    define_shared_flags

    option format : Format = Format::Text, short: "f", description: "Output format"

    def call : Int32?
      case format
      in .text? then stdout.puts "db status: ok"
      in .json? then stdout.puts %({"status":"ok"})
      end
      0
    end
  end

  class Db < Faceplate::Command
    description "Database operations"
    subcommand DbMigrate, aliases: %w[m]
    subcommand DbStatus, as: "stat", aliases: %w[s]
  end

  class Echo < Faceplate::Command
    description "Read from stdin, upcase, write to stdout"
    define_shared_flags
    flag downcase, description: "Downcase instead of upcase"

    def self.format_usage(schema, path) : String
      "Usage: <stdin> | #{path.join(" ")} [OPTIONS]".colorize.bold.to_s
    end

    def call : Int32?
      raw = stdin.gets_to_end
      stdout.print(downcase? ? raw.downcase : raw.upcase)
      0
    end
  end

  class App < Faceplate::Command
    description "Demo CLI exercising every faceplate v0.1 feature"
    version :auto

    builtin_help subcommand: "help"
    builtin_completion
    builtin_man
    builtin_docs

    define_shared_flags

    subcommand Run, aliases: %w[r], group: "Workflow"
    subcommand Validate, aliases: %w[v lint], group: "Workflow"
    subcommand Db, aliases: %w[database], group: "Infrastructure"
    subcommand Echo

    def call : Int32?
      stdout.puts "ran root with verbosity=#{verbosity}"
      0
    end
  end
end

Exhaustive::App.run unless PROGRAM_NAME.includes?("crystal-run-spec")
