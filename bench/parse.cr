require "option_parser"
require "../src/faceplate"

module ParseBench
  ITERATIONS = 20_000
  ROUNDS     =      9
  EMPTY_ENV  = {} of String => String

  alias Result = Tuple(String, Int32, Bool)

  class Command < Faceplate::Command
    flag quiet, short: "q"
    argument message : String = "Running..."
    option repeat : Int32 = 1, short: "r" do
      validate { |count| count > 0 || "must be positive" }
    end
  end

  class Stdlib
    @parser : OptionParser
    @quiet = false
    @repeat = 1

    def initialize
      @parser = OptionParser.new do |parser|
        parser.on("-q", "--quiet", "Suppress output") { @quiet = true }
        parser.on("-r COUNT", "--repeat=COUNT", "Number of repetitions") do |value|
          count = value.to_i?
          raise OptionParser::Exception.new("must be positive") unless count && count > 0
          @repeat = count
        end
        parser.on("-h", "--help", "Show help") { parser.stop }
        parser.on("-V", "--version", "Show version") { parser.stop }
      end
    end

    def parse(argv : Array(String)) : Result
      @repeat = 1
      @quiet = false
      args = argv.dup
      @parser.parse(args)
      raise OptionParser::Exception.new("unexpected argument") if args.size > 1
      {args.first? || "Running...", @repeat, @quiet}
    end
  end

  def self.result(command : Command) : Result
    {command.message, command.repeat, command.quiet?}
  end

  def self.sample(parser, argv, expected)
    GC.collect
    allocated = GC.stats.total_bytes
    elapsed = Time.measure do
      ITERATIONS.times do
        actual = parser.call(argv)
        raise "#{argv.inspect}: expected #{expected}, got #{actual}" unless actual == expected
      end
    end
    bytes = GC.stats.total_bytes - allocated
    {elapsed.total_nanoseconds / ITERATIONS, bytes / ITERATIONS}
  end

  def self.run
    stdlib = Stdlib.new
    parsers = {
      "Faceplate (explicit env)" => ->(argv : Array(String)) { result(Command.parse(argv, EMPTY_ENV)) },
      "OptionParser (reused)"    => ->(argv : Array(String)) { stdlib.parse(argv) },
      "OptionParser (fresh)"     => ->(argv : Array(String)) { Stdlib.new.parse(argv) },
      "Faceplate (default env)"  => ->(argv : Array(String)) { result(Command.parse(argv)) },
    }
    cases = [
      {[] of String, {"Running...", 1, false}},
      { %w[hello], {"hello", 1, false} },
      { %w[hello -r 3 -q], {"hello", 3, true} },
      { %w[--quiet --repeat=3 hello], {"hello", 3, true} },
      { %w[-qr3 -- -literal], {"-literal", 3, true} },
    ]

    puts "Crystal #{Crystal::VERSION}, #{ENV.to_h.size} environment entries, #{ROUNDS} rounds of #{ITERATIONS} parses"
    puts "Median per parse, including result verification; bytes allocated, not resident memory"
    cases.each do |argv, expected|
      puts "\nargv: #{argv.inspect}"
      samples = parsers.transform_values { [] of Tuple(Float64, Float64) }
      parsers.each_value do |parser|
        500.times { raise "unexpected parse result" unless parser.call(argv) == expected }
      end
      ROUNDS.times do |round|
        parsers.keys.rotate(round).each do |name|
          samples[name] << sample(parsers[name], argv, expected)
        end
      end
      samples.each do |name, values|
        nanos = values.map(&.first).sort![ROUNDS // 2]
        bytes = values.map(&.last).sort![ROUNDS // 2]
        printf "  %-26s %9.0f ns %9.0f B\n", name, nanos, bytes
      end
    end
  end
end

ParseBench.run
