require "../../spec_helper"
require "file_utils"

private class AutoVersioned < Faceplate::Command
  version :auto
end

private class Renamed < Faceplate::Command
  name "migrate"
end

private FACEPLATE_SRC = File.expand_path("../../../src", __DIR__)
private STDLIB_PATH   = `crystal env CRYSTAL_PATH`.chomp

private def run_consumer(dir : String) : String
  output = IO::Memory.new
  status = Process.run(
    "crystal",
    ["run", "app.cr"],
    chdir: dir,
    env: {"CRYSTAL_PATH" => "#{FACEPLATE_SRC}:#{STDLIB_PATH}"},
    output: output,
    error: output,
  )
  raise "consumer build/run failed: #{output}" unless status.success?
  output.to_s
end

describe "meta macros" do
  describe "version :auto" do
    it "reads the version from shard.yml at compile time" do
      AutoVersioned.faceplate_version.should eq "0.1.0"
    end

    it "reports the CONSUMING project's version, not faceplate's, when built from the consumer root" do
      dir = File.tempname("faceplate-consumer-")
      Dir.mkdir(dir)
      begin
        File.write(File.join(dir, "shard.yml"), "name: myconsumer\nversion: 9.9.9\n")
        File.write(File.join(dir, "app.cr"), <<-CRYSTAL)
            require "faceplate"
            class MyApp < Faceplate::Command
              version :auto

              def call : Int32?
                0
              end
            end
            puts MyApp.faceplate_version
            CRYSTAL
        run_consumer(dir).should contain "9.9.9"
      ensure
        FileUtils.rm_rf(dir)
      end
    end
  end

  describe "name" do
    it "overrides the derived canonical name" do
      Renamed.faceplate_name.should eq "migrate"
    end
  end
end
