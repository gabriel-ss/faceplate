module Faceplate
  # Reads the first available shard version at compile time.
  # Paths must be shell-escaped because macro backticks invoke a shell.
  macro parse_shard_version(*paths)
    {%
      version = nil
      missing = [] of ::String
      paths.each do |path|
        if version.nil?
          if read_file?(path)
            escaped = path.gsub(/'/, "'\\''")
            version = `shards version '#{escaped.id}'`.stringify.strip
          else
            missing << path
          end
        end
      end
      raise "parse_shard_version: no readable shard.yml. Tried: #{missing.join(", ")}" if version.nil?
      raise "parse_shard_version: `shards version` returned no output for a readable shard.yml — the manifest may be missing a `version:` field." if version.empty?
    %}
    {{ version }}
  end
end
