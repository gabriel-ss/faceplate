require "./generator_fixtures"

describe Faceplate::Generators::Docs do
  it "emits Markdown with usage and options sections" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::Run)
    out.should contain "# run"
    out.should contain "## Usage"
    out.should contain "## Options"
    out.should contain "--port"
    out.should contain "## Arguments"
  end

  it "is reachable via --generate-docs" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::Run, ["--generate-docs"])
    result.success?.should be_true
    result.stdout.should contain "## Usage"
    result.stdout.should contain "## Options"
  end

  it "renders choices for enum arguments" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::EnumArg)
    out.should contain "quick"
    out.should contain "thorough"
  end

  it "does not corrupt digit-leading version strings or text" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::DigitDocs)
    out.should contain "v1.0.0"
    out.should contain "1.5x faster than v2"
    out.should_not contain "\\1"
  end

  it "still defangs a genuine ordered-list marker by escaping the delimiter" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::ListDocs)
    out.should contain "1\\. first"
    out.should_not contain "\\1. first"
  end

  it "nests subcommand headings consistently" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::MdParent)
    out.should match(/^## Usage$/m)
    out.should match(/^## .*md-parent child$/m)
    out.should match(/^### Usage$/m)
    out.should match(/^### Options$/m)
  end

  it "emits the subcommand anchor before its heading" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::MdParent)
    anchor_at = out.index(%(<a name="md_dparent-child")).not_nil!
    heading_at = out.index("## md-parent child").not_nil!
    anchor_at.should be < heading_at
  end

  it "renders each shared-class registration independently" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::SharedRoot)
    out.scan(/^## .*shared-root a$/m).size.should eq 1
    out.scan(/^## .*shared-root b$/m).size.should eq 1
  end

  it "renders root sections at level two" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::RootSectionApp, command_name: "root-section")
    out.should contain "## Usage"
    out.should contain "## Options"
    out.should_not contain "### Options"
  end

  it "distinguishes direct hyphenated commands from nested paths in anchors" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::AnchorRoot, command_name: "anchor")
    out.should contain "anchor-foo_dbar"
    out.should contain "anchor-foo-bar"
  end

  it "renders the resolved leaf when docs are generated from a subcommand" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::ArtifactRoot, ["child", "--generate-docs"])
    result.exit_code.should eq 0
    result.stdout.should contain "child does things"
    result.stdout.should_not contain "root does other things"
  end

  it "renders subcommand artifact paths in usage" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::ArtifactRoot, ["child", "--generate-docs"])
    result.exit_code.should eq 0
    usage_line = result.stdout.lines.find { |l| l.includes?("[OPTIONS]") }
    usage_line.should_not be_nil
    usage_line.not_nil!.should contain " child "
  end

  it "lists nested router children in subcommand blocks" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::NestedRoot, command_name: "nested")
    out.should contain "### Commands"
    out.should contain "leaf"
  end

  it "generates docs for a subcommand that inherits the docs builtin" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::DocsBuiltinRoot, ["sub", "--generate-docs"])
    result.exit_code.should eq 0
    result.stdout.should contain "the leaf"
  end

  it "renders a docs subcommand against the parent command" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::DocsSubcommandApp, ["docs"])
    result.exit_code.should eq 0
    header_block = result.stdout.lines.first(6).join("\n")
    header_block.should contain "my actual app description"
    header_block.should_not contain "Generate Markdown documentation"
  end

  it "escapes pipes in action and option description cells identically" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::ActionCellDocs)
    out.should contain "zap a \\| b"
    out.should contain "pipe c \\| d"
  end

  it "includes descriptions in the root command list" do
    result = Faceplate::TestRunner.run(GeneratorFixtures::CommandsRoot, ["--generate-docs"])
    result.exit_code.should eq 0
    commands_block = result.stdout.split("## Commands").last.split("\n##").first
    commands_block.should contain "Do alpha"
    commands_block.should contain "Do beta"
  end

  it "escapes a backslash-pipe default (backslash first) so the table row survives" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::DocsMarkerEdge)
    row = out.lines.find! { |l| l.includes?("--pipe") }
    row.should contain "a\\\\|b"
  end

  it "renders an empty-string default without bare backticks" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::DocsMarkerEdge)
    row = out.lines.find! { |l| l.includes?("--blank") }
    row.should_not contain "``"
  end

  it "leaves a backslash NOT before a pipe undoubled (code spans are literal)" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::DocsMarkerEdge)
    row = out.lines.find! { |l| l.includes?("--slash") }
    row.should contain "a\\b"
    row.should_not contain "a\\\\b"
  end

  it "orders detailed subcommand sections by group, matching the Commands index" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::DocsGroupOrderRoot)
    a = out.index!("the a command")
    b = out.index!("the b command")
    a.should be < b
  end

  it "de-indents a ≥4-space description line so it isn't a Markdown code block" do
    out = Faceplate::Generators::Docs.render(GeneratorFixtures::DocsIndentedDesc)
    out.should contain "indented tail"
    out.should_not contain "    indented tail"
  end
end
