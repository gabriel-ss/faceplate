require "../spec_helper"

describe "Faceplate exception hierarchy" do
  it "keeps control-flow sentinels out of Faceplate::Error" do
    Faceplate::Exit.new(0).is_a?(Faceplate::Error).should be_false
    Faceplate::ShowHelp.new.is_a?(Faceplate::Error).should be_false
    Faceplate::ShowVersion.new.is_a?(Faceplate::Error).should be_false
    Faceplate::EmitArtifact.new(Faceplate::EmitArtifact::Kind::Man)
      .is_a?(Faceplate::Error).should be_false
  end

  it "roots the sentinels under Faceplate::Sentinel" do
    Faceplate::Exit.new(0).is_a?(Faceplate::Sentinel).should be_true
    Faceplate::ShowHelp.new.is_a?(Faceplate::Sentinel).should be_true
    Faceplate::ShowVersion.new.is_a?(Faceplate::Sentinel).should be_true
  end

  it "maps an out-of-range Exit code to 255 so a failure stays a failure" do
    Faceplate::Exit.new(256).code.should eq 255
    Faceplate::Exit.new(300, "boom").code.should eq 255
    Faceplate::Exit.new(-1).code.should eq 255
    Faceplate::Exit.new(0).code.should eq 0
    Faceplate::Exit.new(42).code.should eq 42
  end

  it "keeps genuine errors under Faceplate::Error, not Sentinel" do
    Faceplate::ParseError.new("bad").is_a?(Faceplate::Error).should be_true
    Faceplate::ParseError.new("bad").is_a?(Faceplate::Sentinel).should be_false
  end

  it "keeps InternalError out of Faceplate::Error so `rescue Error` can't swallow a wiring bug" do
    Faceplate::InternalError.new("x").is_a?(Faceplate::Error).should be_false
    Faceplate::InternalError.new("x").is_a?(Faceplate::Sentinel).should be_false
  end
end
