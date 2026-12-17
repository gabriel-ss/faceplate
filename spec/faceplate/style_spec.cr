require "../spec_helper"

describe Faceplate::Style do
  describe ".color?" do
    it "returns false for non-FileDescriptor IOs (e.g. IO::Memory)" do
      Faceplate::Style.color?(IO::Memory.new).should be_false
    end

    it "returns false when NO_COLOR is set, even on a TTY" do
      Faceplate::Style.color?(IO::Memory.new, {"NO_COLOR" => "1"}).should be_false
    end

    it "treats empty NO_COLOR as unset (per no-color.org spec)" do
      with_empty = Faceplate::Style.color?(IO::Memory.new, {"NO_COLOR" => ""})
      with_unset = Faceplate::Style.color?(IO::Memory.new, {} of String => String)
      with_empty.should eq with_unset
    end
  end

  describe ".configure_for" do
    it "disables Colorize for non-TTY IOs" do
      Colorize.enabled = true
      Faceplate::Style.configure_for(IO::Memory.new)
      Colorize.enabled?.should be_false
    end
  end

  describe ".render" do
    it "returns plain text for non-TTY IOs" do
      io = IO::Memory.new
      result = Faceplate::Style.render("error:", on: io, codes: %w[31 1])
      result.should eq "error:"
    end

    it "honors NO_COLOR for the helper" do
      io = IO::Memory.new
      result = Faceplate::Style.render("error:", on: io, codes: %w[31 1], env: {"NO_COLOR" => "1"})
      result.should eq "error:"
    end
  end

  describe ".strip_ansi" do
    it "strips SGR color" do
      Faceplate::Style.strip_ansi("\e[31mred\e[0m").should eq "red"
    end

    it "strips a DCS string sequence whole, not leaving its payload as text" do
      Faceplate::Style.strip_ansi("\eP+q544e\e\\after").should eq "after"
    end

    it "leaves no ESC byte behind" do
      Faceplate::Style.strip_ansi("a\e]0;title\ab\e_apc\e\\c").should eq "abc"
    end
  end
end
