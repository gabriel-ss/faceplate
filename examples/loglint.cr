require "../src/faceplate"

# Run it:
#   crystal run examples/loglint.cr -- /var/log/app.log
#   crystal run examples/loglint.cr -- --min-level=warn --format=json /var/log/app.log
#   crystal run examples/loglint.cr -- -vv --max-errors=10 /var/log/app.log
#   crystal run examples/loglint.cr -- --help

module Loglint
  enum Format
    Text
    Json
  end

  enum Level
    Debug
    Info
    Warn
    Error
  end

  class App < Faceplate::Command
    name "loglint"
    description "Lint an application log file"
    version "1.0.0"

    builtin_completion

    argument file : Path do
      description "Path to the log file"
    end

    option min_level : Level = Level::Warn, short: "l",
      description: "Minimum log level to report"

    option format : Format = Format::Text, short: "f",
      description: "Output format"

    option max_errors : Int32 = 0 do
      short "m"
      description "Stop after N errors (0 = no limit)"
      validate { |v| v >= 0 || "max_errors must be non-negative, got #{v}" }
    end

    option output : Path?, short: "o",
      description: "Write report to this path instead of stdout"

    option verbosity : Int32 = 0, short: "v", accumulate: true,
      env: "VERBOSITY",
      description: "Verbosity (-v, -vv, -vvv)"

    def call : Int32?
      output_path = output
      sink = output_path ? File.new(output_path.to_s, "w") : stdout
      begin
        if verbosity > 0
          stderr.puts "linting #{file}: min_level=#{min_level} format=#{format}"
        end
        case format
        in .text? then sink.puts "Linted #{file} (min #{min_level}, fmt text)"
        in .json? then sink.puts %({"file":#{file.to_s.inspect},"min_level":#{min_level.to_s.downcase.inspect}})
        end
        0
      ensure
        sink.close if output_path
      end
    end
  end
end

Loglint::App.run
