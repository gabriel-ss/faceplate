require "../spec_helper"

describe Faceplate do
  describe ".suggest" do
    it "keeps the lenient distance-2 match for real typos" do
      Faceplate.suggest("hlep", ["help", "version"]).should eq "help"
    end

    it "caps tolerance at 4 so a long needle can't match a wildly-distant candidate" do
      needle = "a" * 30
      candidate = ("a" * 20) + ("b" * 10)
      Faceplate.suggest(needle, [candidate]).should be_nil
    end

    it "caps tolerance at the needle length so a short needle can't match unrelated candidates" do
      Faceplate.suggest("z", ["ab", "cd"]).should be_nil
    end

    it "returns nil when nothing is within tolerance" do
      Faceplate.suggest("zzzz", ["help", "version"]).should be_nil
    end

    it "does not pair unrelated 2-char tokens (scaled-down tiny tolerance)" do
      Faceplate.suggest("up", ["sub", "add"]).should be_nil
    end

    it "still suggests a genuine single-edit typo at size 3+" do
      Faceplate.suggest("addd", ["add", "sub"]).should eq "add"
    end
  end
end
