require "../../spec_helper"

module GroupSpec
  class AtMostOneCmd < Faceplate::Command
    group :tls, require: :at_most_one do
      option cert : String?
      flag no_tls
    end

    def call : Int32?
      0
    end
  end

  class ExactlyOneCmd < Faceplate::Command
    group :auth, require: :exactly_one do
      option token : String?
      option api_key : String?
    end

    def call : Int32?
      0
    end
  end

  class AtLeastOneCmd < Faceplate::Command
    group :targets, require: :at_least_one do
      flag include_a
      flag include_b
    end

    def call : Int32?
      0
    end
  end

  class TogetherCmd < Faceplate::Command
    group :endpoint, require: :together do
      option host : String?
      option port : Int32?
    end

    def call : Int32?
      0
    end
  end

  class EmptyGroup < Faceplate::Command
    group :nothing, require: :at_most_one do
    end

    def call : Int32?
      0
    end
  end

  class EnvBoolGroup < Faceplate::Command
    group :env, require: :exactly_one do
      flag prod
      flag staging
      flag dev
    end

    def call : Int32?
      0
    end
  end

  class DisplayLabels < Faceplate::Command
    group :auth, require: :exactly_one do
      option api_key : String?, long: "api-key"
      option token : String?
    end

    def call : Int32?
      0
    end
  end

  class AtMostOneDisplayLabels < Faceplate::Command
    group :auth, require: :at_most_one do
      option api_key : String?, long: "api-key"
      option token : String?
    end

    def call : Int32?
      0
    end
  end

  class VariadicLabel < Faceplate::Command
    group :inputs, require: :at_least_one do
      argument files : Array(String) = [] of String
    end

    def call : Int32?
      0
    end
  end

  class CountMember < Faceplate::Command
    group :noise, require: :exactly_one do
      option verbose : Int32 = 0, short: "v", accumulate: true, env: "GROUP_SPEC_VERBOSE"
      flag quiet
    end

    def call : Int32?
      0
    end
  end
end

private def group_error(klass, argv : Array(String), env = {} of String => String) : String?
  populate(klass, argv, env).check_groups
  nil
rescue ex : Faceplate::ParseError
  ex.message
end

private def populate(klass, argv : Array(String), env = {} of String => String) : Faceplate::Command
  instance = klass.new
  Faceplate::Runtime.populate(instance, Faceplate::Parser::Dispatcher.new(klass, argv).resolve, env)
  instance
end

describe "constraint groups" do
  describe "schema registration" do
    it "exposes groups in the Schema" do
      groups = GroupSpec::AtMostOneCmd.schema.groups
      groups.size.should eq 1
      groups[0].name.should eq "tls"
      groups[0].require.should eq Faceplate::GroupInfo::Require::AtMostOne
      groups[0].members.should eq ["cert", "no_tls"]
    end
  end

  describe ":at_most_one" do
    it "passes when none set" do
      populate(GroupSpec::AtMostOneCmd, [] of String).check_groups
    end

    it "passes when exactly one set" do
      populate(GroupSpec::AtMostOneCmd, ["--cert", "/etc/c"]).check_groups
    end

    it "raises when both set" do
      cmd = populate(GroupSpec::AtMostOneCmd, ["--cert", "/etc/c", "--no-tls"])
      expect_raises(Faceplate::ParseError, /at most one/) { cmd.check_groups }
    end
  end

  describe ":exactly_one" do
    it "passes when one set" do
      populate(GroupSpec::ExactlyOneCmd, ["--token", "abc"]).check_groups
    end

    it "raises when none set" do
      cmd = populate(GroupSpec::ExactlyOneCmd, [] of String)
      expect_raises(Faceplate::ParseError, /exactly one/) { cmd.check_groups }
    end

    it "raises when both set" do
      cmd = populate(GroupSpec::ExactlyOneCmd, ["--token", "a", "--api-key", "b"])
      expect_raises(Faceplate::ParseError, /exactly one/) { cmd.check_groups }
    end
  end

  describe ":at_least_one" do
    it "passes when one set" do
      populate(GroupSpec::AtLeastOneCmd, ["--include-a"]).check_groups
    end

    it "raises when none set" do
      cmd = populate(GroupSpec::AtLeastOneCmd, [] of String)
      expect_raises(Faceplate::ParseError, /at least one/) { cmd.check_groups }
    end
  end

  describe ":together" do
    it "passes when none set" do
      populate(GroupSpec::TogetherCmd, [] of String).check_groups
    end

    it "passes when all set" do
      populate(GroupSpec::TogetherCmd, ["--host", "h", "--port", "9000"]).check_groups
    end

    it "raises when partial set" do
      cmd = populate(GroupSpec::TogetherCmd, ["--host", "h"])
      expect_raises(Faceplate::ParseError, /together/) { cmd.check_groups }
    end
  end

  describe "empty optional groups" do
    it "compiles and runs for at_most_one" do
      GroupSpec::EmptyGroup.schema.should_not be_nil
      result = Faceplate::TestRunner.run(GroupSpec::EmptyGroup, [] of String)
      result.success?.should be_true
    end
  end

  describe "Bool false values" do
    it "rejects exactly_one when all values are false" do
      result = Faceplate::TestRunner.run(GroupSpec::EnvBoolGroup, ["--prod=false"])
      result.exit_code.should eq 2
      result.stderr.should contain "exactly one"
    end

    it "accepts the truthy member" do
      result = Faceplate::TestRunner.run(GroupSpec::EnvBoolGroup, ["--prod"])
      result.success?.should be_true
    end
  end

  describe "display labels" do
    it "renders long-form labels in terminal help group lines" do
      result = Faceplate::TestRunner.run(GroupSpec::AtMostOneDisplayLabels, ["--help"])
      result.exit_code.should eq 0
      result.stdout.should contain "--api-key"
      group_line = result.stdout.lines.find { |line| line.includes?("auth") && line.includes?(":") }
      group_line.should_not be_nil
      group_line.not_nil!.should contain "--api-key"
      group_line.not_nil!.should contain "--token"
    end

    it "uses display labels in violation messages" do
      result = Faceplate::TestRunner.run(GroupSpec::DisplayLabels, ["--api-key", "x", "--token", "y"])
      result.exit_code.should eq 2
      result.stderr.should contain "--api-key"
      result.stderr.should contain "--token"
    end

    it "keeps variadic positional ellipses in violation labels" do
      result = Faceplate::TestRunner.run(GroupSpec::VariadicLabel, [] of String)
      result.exit_code.should_not eq 0
      result.stderr.should contain "<FILES...>"
    end
  end

  describe "exact violation messages" do
    it "at_most_one lists every member and the set ones" do
      group_error(GroupSpec::AtMostOneCmd, ["--cert", "/etc/c", "--no-tls"]).should eq "group `tls` allows at most one of --cert, --no-tls (set: --cert, --no-tls)"
    end

    it "exactly_one distinguishes none-set from too-many-set" do
      group_error(GroupSpec::ExactlyOneCmd, [] of String).should eq "group `auth` requires exactly one of --token, --api-key (none were set)"
      group_error(GroupSpec::ExactlyOneCmd, ["--api-key", "b", "--token", "a"]).should eq "group `auth` requires exactly one of --token, --api-key (set: --token, --api-key)"
    end

    it "at_least_one reports none set" do
      group_error(GroupSpec::AtLeastOneCmd, [] of String).should eq "group `targets` requires at least one of --include-a, --include-b (none were set)"
    end

    it "together reports the partial set" do
      group_error(GroupSpec::TogetherCmd, ["--port", "1"]).should eq "group `endpoint` requires all of --host, --port together (set: --port)"
    end

    it "counts a count member only once it is above zero" do
      group_error(GroupSpec::CountMember, [] of String).should eq "group `noise` requires exactly one of --verbose, --quiet (none were set)"
      group_error(GroupSpec::CountMember, ["-v", "--quiet"]).should eq "group `noise` requires exactly one of --verbose, --quiet (set: --verbose, --quiet)"
      group_error(GroupSpec::CountMember, ["-vv"]).should be_nil
      # An env-sourced zero is "set" by source but must not count toward the group.
      group_error(GroupSpec::CountMember, ["--quiet"], {"GROUP_SPEC_VERBOSE" => "0"}).should be_nil
      group_error(GroupSpec::CountMember, ["--quiet"], {"GROUP_SPEC_VERBOSE" => "2"}).should eq "group `noise` requires exactly one of --verbose, --quiet (set: --verbose, --quiet)"
    end
  end
end
