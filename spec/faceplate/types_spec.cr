require "../spec_helper"

private enum Status
  Pending
  Active
  Done
end

private struct Coordinate
  include Faceplate::Parsable

  getter lat : Float64
  getter lon : Float64

  def initialize(@lat : Float64, @lon : Float64)
  end

  def self.parse(raw : String) : self
    lat, lon = raw.split(',', 2)
    new(lat.to_f, lon.to_f)
  end
end

describe Faceplate::Types do
  describe ".parse_bool" do
    it "accepts truthy forms" do
      %w[true 1 yes on TRUE True].each do |raw|
        Faceplate::Types.parse_bool(raw).should be_true
      end
    end

    it "accepts falsy forms" do
      %w[false 0 no off FALSE].each do |raw|
        Faceplate::Types.parse_bool(raw).should be_false
      end
    end

    it "rejects garbage" do
      expect_raises(Faceplate::ParseError) { Faceplate::Types.parse_bool("maybe") }
    end
  end

  describe ".parse_span" do
    it "parses single units" do
      Faceplate::Types.parse_span("500ms").should eq 500.milliseconds
      Faceplate::Types.parse_span("3s").should eq 3.seconds
      Faceplate::Types.parse_span("2d").should eq 2.days
    end

    it "parses the sub-millisecond units" do
      Faceplate::Types.parse_span("250us").should eq 250.microseconds
      Faceplate::Types.parse_span("500ns").should eq 500.nanoseconds
    end

    it "accepts units case-insensitively" do
      Faceplate::Types.parse_span("1H30M").should eq 1.hour + 30.minutes
      Faceplate::Types.parse_span("250MS").should eq 250.milliseconds
    end

    it "sums concatenated units" do
      Faceplate::Types.parse_span("1h30m").should eq 1.hour + 30.minutes
      Faceplate::Types.parse_span("1d12h30m").should eq 1.day + 12.hours + 30.minutes
    end

    it "rejects trailing junk" do
      expect_raises(Faceplate::ParseError) { Faceplate::Types.parse_span("1hgarbage") }
    end

    it "rejects repeated or out-of-order units" do
      expect_raises(Faceplate::ParseError, /largest-first, each at most once/) { Faceplate::Types.parse_span("1h1h") }
      expect_raises(Faceplate::ParseError, /largest-first, each at most once/) { Faceplate::Types.parse_span("1s1h") }
    end

    it "rejects empty leftovers" do
      expect_raises(Faceplate::ParseError) { Faceplate::Types.parse_span("") }
    end

    it "raises ParseError (not a stdlib ArgumentError) on an out-of-range component" do
      expect_raises(Faceplate::ParseError, /out of range/) do
        Faceplate::Types.parse_span("99999999999999999999s")
      end
    end

    it "raises ParseError (not OverflowError) when a valid Int64 overflows the span" do
      expect_raises(Faceplate::ParseError, /out of range/) do
        Faceplate::Types.parse_span("999999999999999d")
      end
    end
  end

  describe ".parse" do
    it "dispatches integer types" do
      Faceplate::Types.parse("42", Int32).should eq 42
      Faceplate::Types.parse("42", Int64).should eq 42_i64
      Faceplate::Types.parse("255", UInt8).should eq 255_u8
    end

    it "dispatches float types" do
      Faceplate::Types.parse("3.14", Float64).should eq 3.14
      Faceplate::Types.parse("2.5", Float32).should eq 2.5_f32
    end

    it "rejects non-finite floats (strtod accepts nan/inf, we don't)" do
      expect_raises(ArgumentError) { Faceplate::Types.parse("nan", Float64) }
      expect_raises(ArgumentError) { Faceplate::Types.parse("inf", Float64) }
      expect_raises(ArgumentError) { Faceplate::Types.parse("infinity", Float64) }
      expect_raises(ArgumentError) { Faceplate::Types.parse("-inf", Float32) }
      expect_raises(ArgumentError) { Faceplate::Types.parse("nan", Float32) }
    end

    it "dispatches String, Path, URI" do
      Faceplate::Types.parse("hi", String).should eq "hi"
      Faceplate::Types.parse("/tmp/x", Path).should eq Path.new("/tmp/x")
      Faceplate::Types.parse("https://example.com", URI).host.should eq "example.com"
    end

    it "dispatches Time via RFC3339" do
      ts = Faceplate::Types.parse("2026-06-20T12:30:45Z", Time)
      ts.year.should eq 2026
      ts.month.should eq 6
    end

    it "dispatches Time::Span via parse_span" do
      Faceplate::Types.parse("90s", Time::Span).should eq 90.seconds
    end

    it "dispatches enums via .parse" do
      Faceplate::Types.parse("Active", Status).should eq Status::Active
    end

    it "dispatches Parsable user types" do
      coord = Faceplate::Types.parse("1.0,2.0", Coordinate)
      coord.lat.should eq 1.0
      coord.lon.should eq 2.0
    end
  end
end
