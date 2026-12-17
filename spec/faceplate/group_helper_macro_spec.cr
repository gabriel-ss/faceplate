require "../spec_helper"

macro extra_auth_flags
  flag api_key
  flag bearer_token
end

macro endpoint_pair
  option host : String?
  option port : Int32?
end

module GroupHelperMacroSpec
  class App < Faceplate::Command
    group :auth, require: :exactly_one do
      flag token
      extra_auth_flags
    end

    group :endpoint, require: :together do
      endpoint_pair
    end

    def call : Int32?
      0
    end
  end
end

private def run(argv)
  Faceplate::TestRunner.run(GroupHelperMacroSpec::App, argv)
end

describe "group enrollment across helper-macro expansions" do
  it "schema reports the macro-expanded fields as group members" do
    schema = GroupHelperMacroSpec::App.schema
    auth = schema.groups.find { |g| g.name == "auth" }.not_nil!
    auth.members.sort.should eq ["api_key", "bearer_token", "token"]

    endpoint = schema.groups.find { |g| g.name == "endpoint" }.not_nil!
    endpoint.members.sort.should eq ["host", "port"]
  end

  describe ":exactly_one with helper-emitted members" do
    it "passes when exactly one is set" do
      run(["--token"]).success?.should be_true
      run(["--api-key"]).success?.should be_true
      run(["--bearer-token"]).success?.should be_true
    end

    it "fails when none is set" do
      result = run([] of String)
      result.exit_code.should eq 2
      result.stderr.should contain "exactly one"
    end

    it "fails when two are set — including one direct, one macro-emitted" do
      result = run(["--token", "--api-key"])
      result.exit_code.should eq 2
      result.stderr.should contain "exactly one"
      result.stderr.should contain "--token"
      result.stderr.should contain "--api-key"
    end

    it "fails when both macro-emitted members are set" do
      result = run(["--api-key", "--bearer-token"])
      result.exit_code.should eq 2
      result.stderr.should contain "exactly one"
      result.stderr.should contain "--api-key"
      result.stderr.should contain "--bearer-token"
    end
  end

  describe ":together with all-macro-emitted members" do
    it "passes when both host and port are set" do
      run(["--api-key", "--host", "h", "--port", "9000"]).success?.should be_true
    end

    it "fails on partial — host without port" do
      result = run(["--api-key", "--host", "h"])
      result.exit_code.should eq 2
      result.stderr.should contain "together"
    end
  end
end
