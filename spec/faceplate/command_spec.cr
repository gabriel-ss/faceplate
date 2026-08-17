require "../spec_helper"

private class FoundationProbe < Faceplate::Command
end

describe Faceplate::Command do
  it "initializes per-subclass accumulator constants via the inherited hook" do
    FoundationProbe::FACEPLATE_SUBCOMMANDS.should eq [] of Nil
    FoundationProbe::FACEPLATE_HOOKS_BEFORE.should eq [] of Nil
    FoundationProbe::FACEPLATE_HOOKS_AFTER.should eq [] of Nil
    FoundationProbe::FACEPLATE_HOOKS_ON_ERROR.should eq [] of Nil
  end

  it "derives a canonical name from the class" do
    FoundationProbe.faceplate_name.should eq "foundation-probe"
  end

  it "defaults description and version to nil" do
    FoundationProbe.faceplate_description.should be_nil
    FoundationProbe.faceplate_version.should be_nil
  end

  it "defaults aliases to empty" do
    FoundationProbe.faceplate_aliases.should eq [] of String
  end

  it "exposes a default call returning nil" do
    cmd = FoundationProbe.new
    cmd.call.should be_nil
  end

  it "surfaces an unknown-field `__faceplate_set` as an internal error, not a parse error" do
    cmd = FoundationProbe.new
    ex = expect_raises(Exception) do
      cmd.__faceplate_set("bogus", "x", ::Faceplate::Sources::Source::Argv)
    end
    ex.should_not be_a(::Faceplate::ParseError)
    ex.message.not_nil!.should contain "internal:"
  end
end
