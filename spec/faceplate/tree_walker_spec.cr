require "../spec_helper"

module TreeWalkerSpec
  class Leaf < Faceplate::Command
    def call : Int32?
      0
    end
  end

  class BranchA < Faceplate::Command
    subcommand Leaf, as: "leaf"

    def call : Int32?
      0
    end
  end

  class BranchB < Faceplate::Command
    subcommand Leaf, as: "leaf"

    def call : Int32?
      0
    end
  end

  class Root < Faceplate::Command
    subcommand BranchA, as: "a"
    subcommand BranchB, as: "b"

    def call : Int32?
      0
    end
  end
end

describe Faceplate::TreeWalker do
  it "emits one path per distinct route, rendering a shared class once per path" do
    paths = [] of Array(String)
    classes = [] of Faceplate::Command.class
    Faceplate::TreeWalker.walk(TreeWalkerSpec::Root, ["root"]) do |path, klass|
      paths << path
      classes << klass
    end

    paths.should eq [
      ["root"],
      ["root", "a"],
      ["root", "a", "leaf"],
      ["root", "b"],
      ["root", "b", "leaf"],
    ]
    classes.count(TreeWalkerSpec::Leaf).should eq 2
  end

  it "raises a clear diagnostic when the path count exceeds the cap" do
    expect_raises(Faceplate::InternalError, /more than 2 documented paths/) do
      Faceplate::TreeWalker.walk(TreeWalkerSpec::Root, ["root"], max_paths: 2) { |_, _| }
    end
  end

  it "allows a tree whose path count is exactly at the cap" do
    count = 0
    Faceplate::TreeWalker.walk(TreeWalkerSpec::Root, ["root"], max_paths: 5) { |_, _| count += 1 }
    count.should eq 5
  end

  it "threads one budget across sibling subtree walks so the cap is global" do
    expect_raises(Faceplate::InternalError, /more than 3 documented paths/) do
      count = Faceplate::TreeWalker.walk(TreeWalkerSpec::BranchA, ["a"], max_paths: 3) { |_, _| }
      Faceplate::TreeWalker.walk(TreeWalkerSpec::BranchB, ["b"], max_paths: 3, count: count) { |_, _| }
    end
  end

  it "keeps a per-subtree budget when count is not threaded" do
    Faceplate::TreeWalker.walk(TreeWalkerSpec::BranchA, ["a"], max_paths: 3) { |_, _| }.should eq 2
    Faceplate::TreeWalker.walk(TreeWalkerSpec::BranchB, ["b"], max_paths: 3) { |_, _| }.should eq 2
  end
end
