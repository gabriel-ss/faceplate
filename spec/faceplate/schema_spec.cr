require "../spec_helper"

describe Faceplate::Schema do
  describe "hand-built schema data" do
    it "preserves command metadata" do
      schema = Faceplate::Schema.new(
        command_name: "x",
        description: "Foo & Bar",
        fields: [
          Faceplate::FieldInfo.new(
            kind: :argument, name: "thing", type_name: "String",
            has_default: false, required: true,
            description: "<a & b>",
          ),
        ] of Faceplate::FieldInfo,
      )
      schema.command_name.should eq "x"
    end
  end
end
