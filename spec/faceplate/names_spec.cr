require "../spec_helper"

describe Faceplate::Names do
  describe ".canonical" do
    it "downcases a single-word class" do
      Faceplate::Names.canonical("Server").should eq "server"
    end

    it "splits CamelCase on word boundaries with kebab" do
      Faceplate::Names.canonical("BuildAssets").should eq "build-assets"
    end

    it "uses only the last :: segment" do
      Faceplate::Names.canonical("App::Commands::DbMigrate").should eq "db-migrate"
    end

    it "handles acronyms via String#underscore" do
      Faceplate::Names.canonical("JSONExport").should eq "json-export"
    end
  end

  describe ".kebab" do
    it "rewrites underscores to hyphens" do
      Faceplate::Names.kebab("dry_run").should eq "dry-run"
    end
  end
end
