require "../../spec_helper"

private class Sample < Faceplate::Command
  disable_builtins

  description "A sample command"
  version "1.2.3"
  aliases "smpl", "s"

  option port : Int32 = 8080,
    short: "pP", env: "PORT", description: "Port to bind to"

  option host : String = "0.0.0.0" do
    short "h"
    aliases ["bind-addr"]
    description "Bind address"
  end

  argument config : Path = Path.new("/etc/sample.yml"), description: "Config file"

  flag dry_run, short: "n"

  def call : Int32?
    stdout.puts "port=#{port} host=#{host} config=#{config} dry_run=#{dry_run?}"
    0
  end

  def self.field(name : String)
    schema.find_by_name(name).not_nil!
  end
end

describe "field DSL macros" do
  describe "option" do
    it "emits a typed ivar with default and a getter" do
      Sample.new.port.should eq 8080
    end

    it "exposes the option's declared properties in the schema" do
      field = Sample.field("port")
      field.option?.should be_true
      field.short.should eq "pP"
      field.env.should eq "PORT"
      field.description.should eq "Port to bind to"
      field.has_default?.should be_true
    end

    it "merges block-form properties over kwargs" do
      field = Sample.field("host")
      field.short.should eq "h"
      field.aliases.should eq ["bind-addr"]
      field.description.should eq "Bind address"
    end
  end

  describe "argument" do
    it "records a positional argument with its default" do
      field = Sample.field("config")
      field.argument?.should be_true
      field.has_default?.should be_true
    end
  end

  describe "flag" do
    it "creates a bool field with both name and name? getters" do
      sample = Sample.new
      sample.dry_run.should be_false
      sample.dry_run?.should be_false
    end

    it "records a flag as a boolean option" do
      field = Sample.field("dry_run")
      field.option?.should be_true
      field.switch?.should be_true
      field.short.should eq "n"
      field.has_default?.should be_true
    end
  end
end

describe "block-form metadata" do
  it "preserves the declared short spelling" do
    Sample.field("host").short.should eq "h"
  end
end

describe "meta macros" do
  it "stores the description" do
    Sample.faceplate_description.should eq "A sample command"
  end

  it "stores a literal version" do
    Sample.faceplate_version.should eq "1.2.3"
  end

  it "stores aliases as a String array" do
    Sample.faceplate_aliases.should eq %w[smpl s]
  end
end
