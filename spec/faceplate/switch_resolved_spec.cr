require "../spec_helper"

module SwitchResolvedSpec
  alias MyBool = Bool

  class App < Faceplate::Command
    option color : MyBool = false
    option label : String?, short: "l"

    def call : Int32?
      stdout.puts "color=#{color?}"
      0
    end
  end
end

describe "Bool detection via resolved type" do
  it "schema treats a type-aliased Bool as a switch" do
    field = SwitchResolvedSpec::App.schema.find_by_name("color").not_nil!
    field.switch?.should be_true
  end

  it "matcher treats --color as a parameterless switch" do
    result = Faceplate::TestRunner.run(SwitchResolvedSpec::App, ["--color"])
    result.success?.should be_true
    result.stdout.should contain "color=true"
  end

  it "the `?`-getter is emitted for aliased Bool" do
    SwitchResolvedSpec::App.new.responds_to?(:color?).should be_true
  end
end
