require "../spec_helper"

module TypeAliasesSpec
  alias TagsAlias = Array(String)
  alias HeadersAlias = Hash(String, String)
  alias MaybeStringAlias = String?
  alias MaybeIntAlias = Int32?

  class App < Faceplate::Command
    option tags : TagsAlias, description: "Tags"
    option headers : HeadersAlias, description: "Headers"
    option label : MaybeStringAlias = nil, description: "Label"
    option count : MaybeIntAlias = nil, description: "Count"

    def call : Int32?
      stdout.puts "tags=#{tags.join(",")}"
      stdout.puts "headers=#{headers.map { |k, v| "#{k}=#{v}" }.join(",")}"
      stdout.puts "label=#{label.inspect}"
      stdout.puts "count=#{count.inspect}"
      0
    end
  end
end

describe "type-alias classification by resolved type" do
  describe "alias to Array(T)" do
    it "schema marks the field as multi (variadic/repeat)" do
      field = TypeAliasesSpec::App.schema.find_by_name("tags").not_nil!
      field.multi?.should be_true
      field.required?.should be_false
    end

    it "matcher routes repeated --tags through the Array setter" do
      result = Faceplate::TestRunner.run(TypeAliasesSpec::App,
        ["--tags", "a", "--tags", "b", "--tags", "c"])
      result.success?.should be_true
      result.stdout.should contain "tags=a,b,c"
    end
  end

  describe "alias to Hash(K, V)" do
    it "schema marks the field as multi" do
      field = TypeAliasesSpec::App.schema.find_by_name("headers").not_nil!
      field.multi?.should be_true
      field.required?.should be_false
    end

    it "matcher routes --headers k=v through the Hash setter" do
      result = Faceplate::TestRunner.run(TypeAliasesSpec::App,
        ["--headers", "k1=v1", "--headers", "k2=v2"])
      result.success?.should be_true
      result.stdout.should match(/headers=k1=v1,k2=v2|headers=k2=v2,k1=v1/)
    end

    it "schema marks the aliased Hash field as hash? (from the resolved type)" do
      field = TypeAliasesSpec::App.schema.find_by_name("headers").not_nil!
      field.hash?.should be_true
    end

    it "renders the `KEY=` value placeholder in help/docs/man" do
      TypeAliasesSpec::App.format_help.should contain "--headers=KEY="
      Faceplate::Generators::Docs.render(TypeAliasesSpec::App).should contain "--headers=KEY="
      Faceplate::Generators::Man.render(TypeAliasesSpec::App).should contain "KEY="
    end
  end

  describe "alias to T?" do
    it "schema treats `alias MaybeStringAlias = String?` as non-required" do
      field = TypeAliasesSpec::App.schema.find_by_name("label").not_nil!
      field.required?.should be_false
    end

    it "the field's getter returns nil when no value supplied" do
      result = Faceplate::TestRunner.run(TypeAliasesSpec::App, [] of String)
      result.success?.should be_true
      result.stdout.should contain "label=nil"
      result.stdout.should contain "count=nil"
    end

    it "the field is settable from argv as the underlying type" do
      result = Faceplate::TestRunner.run(TypeAliasesSpec::App,
        ["--label", "hi", "--count", "42"])
      result.success?.should be_true
      result.stdout.should contain "label=\"hi\""
      result.stdout.should contain "count=42"
    end
  end
end
