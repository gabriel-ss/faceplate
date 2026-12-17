require "./generator_fixtures"

describe Faceplate::Generators::Man do
  it "emits roff with TH, NAME, SYNOPSIS, OPTIONS sections" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::Run)
    out.should contain ".TH RUN"
    out.should contain ".SH NAME"
    out.should contain "Run the thing"
    out.should contain ".SH SYNOPSIS"
    out.should contain ".SH OPTIONS"
    out.should contain "\\-\\-port"
    out.should contain "\\-\\-verbose"
    out.should_not contain "--port"
    out.should contain ".SH ARGUMENTS"
    out.should contain "INPUT"
  end

  it "is reachable via --generate-man" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::Run, ["--generate-man"])
    result.success?.should be_true
    result.stdout.should contain ".TH"
  end

  it "escapes dashes in a default marker so the value round-trips" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::DashDefaultMan)
    out.should contain "us\\-east\\-1"
    out.should_not contain "us-east-1"
  end

  it "renders choices for enum arguments" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::EnumArg)
    out.should contain "Choices: quick, thorough"
  end

  it "renders subcommand artifact paths in the synopsis" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::ArtifactRoot, ["child", "--generate-man"])
    result.exit_code.should eq 0
    synopsis_line = result.stdout.lines.find { |l| l.starts_with?(".B ") && l.includes?("[OPTIONS]") }
    synopsis_line.should_not be_nil
    synopsis_line.not_nil!.should contain " child "
  end

  it "lists nested router children in subcommand blocks" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::NestedRoot, command_name: "nested")
    out.should contain "Commands:"
    out.should contain "leaf"
  end

  it "omits a nested leaf's own subsection from its page" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::ManRoot, ["mid", "leaf", "--generate-man"])
    result.exit_code.should eq 0
    result.stdout.should contain ".SH NAME"
    result.stdout.lines.count { |l| l.starts_with?(".SS ") }.should eq 0
  end

  it "uses the full command path in the .TH title" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::ManThRoot, command_name: "manroot sub")
    out.should contain ".TH MANROOT\\-SUB"
    out.should_not match(/^\.TH MANROOT[ ]/)
    out.should contain "manroot\\-sub manual"
  end

  it "names the page with the hyphenated path in .SH NAME (for whatis/apropos)" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::ManThRoot, command_name: "manroot sub")
    out.should match(/\.SH NAME\nmanroot\\-sub/)
    out.should_not match(/\.SH NAME\nmanroot sub/)
  end

  it "roff-escapes hyphens in the command name and argument value-name" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::KebabRoot, command_name: "my-tool")
    out.should contain "my\\-tool"
    out.should contain "IN\\-FILE"
    out.should_not contain "IN-FILE"
  end

  it "roff-escapes hyphens in subcommand verbs (.SS and list)" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::KebabRouter, command_name: "my-tool")
    out.should contain "do\\-thing"
    out.should_not contain "do-thing"
  end

  it "doubles a double-quote in the .TH version field" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::QuotedVersion)
    out.should contain %(1.0""evil)
  end

  it "dash-escapes a semver pre-release version in the .TH footer" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::PreReleaseVersion)
    th = out.lines.find! { |l| l.starts_with?(".TH") }
    th.should contain "1.0.0\\-beta.1"
    th.should_not contain "1.0.0-beta.1"
  end

  it "escapes a double-quote in a section label on the .SH macro line" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::QuotedLabel)
    sh_line = out.lines.find { |l| l.starts_with?(".SH SAY") }.not_nil!
    sh_line.should contain "\\(dq"
    sh_line.should_not contain '"'
  end

  it "escapes a backslash in a section label as `\\e` on the .SH macro line" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::BackslashLabel)
    sh_line = out.lines.find { |l| l.starts_with?(".SH BACK") }.not_nil!
    sh_line.should contain "BACK\\eSLASH"
    sh_line.should_not contain "BACK\\\\SLASH"
  end

  it "renders the repeat `...` marker for Array and Hash options" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::RepeatOpts)
    out.should contain "TAGS..."
    out.should contain "VAL..."
  end

  it "orders top-level ARGUMENTS before OPTIONS" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::Run)
    args_at = out.index(".SH ARGUMENTS").not_nil!
    opts_at = out.index(".SH OPTIONS").not_nil!
    args_at.should be < opts_at
  end

  it "splits a multi-line description into NAME (first line) and DESCRIPTION" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::MultiLineDesc, command_name: "multi")
    out.should match(/\.SH NAME\nmulti \\- First line summary\n/)
    out.should_not contain ".SH NAME\nmulti \\- First line summary\nSecond"
    out.should contain ".SH DESCRIPTION\nFirst line summary\n.br\nSecond paragraph with detail."
  end

  it "escapes a backtick in an example so groff doesn't render it as U+2018" do
    out = Faceplate::Generators::Man.render(GeneratorFixtures::BacktickExample)
    out.should contain "\\(ga"
    out.should_not contain '`'
  end
end
