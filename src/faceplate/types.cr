require "uri"
require "./errors"
require "./parsable"

module Faceplate
  module Types
    extend self

    def parse_bool(raw : String) : Bool
      case raw.downcase
      when "true", "1", "yes", "on"
        true
      when "false", "0", "no", "off"
        false
      else
        raise ParseError.new("invalid boolean: #{raw.inspect}")
      end
    end

    # The group ORDER encodes the grammar: units largest-first, each at most
    # once, no trailing junk (`\A…\z`), non-empty (`(?=.)`). `m(?!s)` keeps
    # `1ms` binding to the milliseconds group instead of minutes + junk.
    SPAN_RE = /\A(?=.)(?:(\d+)d)?(?:(\d+)h)?(?:(\d+)m(?!s))?(?:(\d+)s)?(?:(\d+)ms)?(?:(\d+)us)?(?:(\d+)ns)?\z/i

    def parse_span(raw : String) : Time::Span
      m = SPAN_RE.match(raw) ||
          raise ParseError.new("invalid duration: #{raw.inspect} — expected units largest-first, each at most once (e.g. `1h30m`)")
      total = Time::Span.zero
      # Per-unit `Time::Span` constructors (not flattened nanosecond
      # multipliers): a Span holds seconds + nanoseconds internally, so
      # `200000d` is representable but would overflow an Int64 ns accumulator.
      {% for name, index in [:days, :hours, :minutes, :seconds, :milliseconds, :microseconds, :nanoseconds] %}
        if digits = m[{{ index + 1 }}]?
          total += digits.to_i64.{{ name.id }}
        end
      {% end %}
      total
    rescue ArgumentError | OverflowError
      # The regex admits only digits, so either one means a component or the sum overflowed.
      raise ParseError.new("invalid duration: #{raw.inspect} is out of range")
    end

    {% for type, suffix in {Int8: "i8", Int16: "i16", Int32: "i32", Int64: "i64", UInt8: "u8", UInt16: "u16", UInt32: "u32", UInt64: "u64"} %}
      def parse(raw : String, t : {{ type.id }}.class) : {{ type.id }}
        raw.to_{{ suffix.id }}(whitespace: false)
      end
    {% end %}

    {% for type, suffix in {Float32: "f32", Float64: "f64"} %}
      def parse(raw : String, t : {{ type.id }}.class) : {{ type.id }}
        value = raw.to_{{ suffix.id }}(whitespace: false)
        raise ArgumentError.new("not a finite number") unless value.finite?
        value
      end
    {% end %}

    def parse(raw : String, t : Bool.class) : Bool
      parse_bool(raw)
    end

    def parse(raw : String, t : String.class) : String
      raw
    end

    def parse(raw : String, t : ::Path.class) : ::Path
      ::Path.new(raw)
    end

    def parse(raw : String, t : ::URI.class) : ::URI
      ::URI.parse(raw)
    end

    def parse(raw : String, t : ::Time.class) : ::Time
      ::Time.parse_rfc3339(raw)
    end

    def parse(raw : String, t : ::Time::Span.class) : ::Time::Span
      parse_span(raw)
    end

    def parse(raw : String, t : T.class) : T forall T
      {% if T < ::Enum || T < ::Faceplate::Parsable %}
        # The (String → self) contract is compile-enforced in two halves:
        # `Parsable::ClassMethods`' abstract def (existence + String arg) and
        # this method's `: T` return bound (a `parse` returning the wrong
        # type fails to instantiate here).
        T.parse(raw)
      {% else %}
        {% raise "Faceplate::Types.parse: unsupported type #{T}. Include Faceplate::Parsable and define `self.parse(raw : String) : self`, or use a built-in type." %}
      {% end %}
    end
  end
end
