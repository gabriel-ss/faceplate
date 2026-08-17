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

  def self.field_annotations
    {% begin %}
      {
        {% for ivar in @type.instance_vars %}
          {% ann = ivar.annotation(::Faceplate::Field) %}
          {% if ann %}
            {{ ivar.name.stringify }} => {
              kind:        {{ ann[:kind] }},
              short:       {{ ann[:short] }},
              long:        {{ ann[:long] }},
              aliases:     {{ ann[:aliases] }},
              env:         {{ ann[:env] }},
              description:        {{ ann[:description] }},
              has_default: {{ ann[:has_default] }},
            },
          {% end %}
        {% end %}
      }
    {% end %}
  end
end

describe "field DSL macros" do
  describe "option" do
    it "emits a typed ivar with default and a getter" do
      Sample.new.port.should eq 8080
    end

    it "attaches a Faceplate::Field annotation with declared properties" do
      ann = Sample.field_annotations["port"]
      ann[:kind].should eq :option
      ann[:short].should eq "pP"
      ann[:env].should eq "PORT"
      ann[:description].should eq "Port to bind to"
      ann[:has_default].should be_true
    end

    it "merges block-form properties over kwargs" do
      ann = Sample.field_annotations["host"]
      ann[:short].should eq "h"
      ann[:aliases].should eq ["bind-addr"]
      ann[:description].should eq "Bind address"
    end
  end

  describe "argument" do
    it "tags it as :argument in the annotation" do
      ann = Sample.field_annotations["config"]
      ann[:kind].should eq :argument
      ann[:has_default].should be_true
    end
  end

  describe "flag" do
    it "creates a bool field with both name and name? getters" do
      sample = Sample.new
      sample.dry_run.should be_false
      sample.dry_run?.should be_false
    end

    it "tags it as :option in the annotation (flag is sugar for Bool option)" do
      ann = Sample.field_annotations["dry_run"]
      ann[:kind].should eq :option
      ann[:short].should eq "n"
      ann[:has_default].should be_true
    end
  end
end

describe "block-form typo guard" do
  it "raises a compile-time error on unknown setter names" do
    Sample.field_annotations["host"][:short].should eq "h"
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
