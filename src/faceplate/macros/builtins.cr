require "../command"

module Faceplate
  abstract class Command
    BUILTIN_KINDS = {
      help:       {ivar: "help", flag: "--help", short: "-h", on: true, description: "Show this help", command: "::Faceplate::Builtin::HelpCommand"},
      version:    {ivar: "version", flag: "--version", short: "-V", on: true, description: "Show version", command: "::Faceplate::Builtin::VersionCommand"},
      completion: {ivar: "generate_completion", flag: "--generate-completion", short: nil, on: false, description: "Generate shell completion script (bash, zsh, fish)", command: "::Faceplate::Builtin::CompletionCommand"},
      man:        {ivar: "generate_man", flag: "--generate-man", short: nil, on: false, description: "Generate man page (roff)", command: "::Faceplate::Builtin::ManCommand"},
      docs:       {ivar: "generate_docs", flag: "--generate-docs", short: nil, on: false, description: "Generate Markdown documentation", command: "::Faceplate::Builtin::DocsCommand"},
    }

    {% for kind in BUILTIN_KINDS.keys %}
      macro builtin_{{ kind }}(**opts)
        \{% FACEPLATE_PENDING_BUILTINS << {kind: {{ kind.symbolize }}, opts: opts, site: @caller.first} %}
        \{% if opts.has_key?(:description) %}
          private class_getter __faceplate_{{ kind }}_description : ::String do
            \{{ opts[:description] }}
          end
        \{% end %}
      end

      private def self.__faceplate_{{ kind }}_description : ::String?
        nil
      end
    {% end %}

    private macro __faceplate_configure_builtins
      {%
        FACEPLATE_PENDING_BUILTINS.each do |entry|
          kind = entry[:kind]
          opts = entry[:opts]
          name = "builtin_#{kind.id}"
          defaults = ::Faceplate::Command::BUILTIN_KINDS[kind]
          opts.each do |key, value|
            if key == :description
              if value.is_a?(StringLiteral)
                value.raise "`description:` on `#{name.id}` contains control characters" if value =~ /[\x00-\x09\x0b-\x1f\x7f]/
              elsif value.class_name.ends_with?("Literal")
                value.raise "`description:` on `#{name.id}` expects a String expression"
              end
            else
              value.raise "unknown kwarg `#{key}:` on `#{name.id}` (valid: flag, short, subcommand, description)" unless %w[flag short subcommand].includes?(key.stringify)
              value.raise "`#{key}:` on `#{name.id}` must be a String literal or `false`" if value && !value.is_a?(StringLiteral)
              value.raise "`#{key}:` on `#{name.id}` can't be an empty string" if value && value.empty?
            end
          end
          flag = opts[:flag]
          short = opts[:short]
          subcommand = opts[:subcommand]
          if flag
            long = flag.gsub(/^--/, "")
            flag.raise "`flag:` on `#{name.id}` looks like a short flag; use `short:` for aliases" if long.starts_with?("-")
            flag.raise "`flag:` on `#{name.id}` is not a valid flag name: #{flag}" unless long =~ ::Faceplate::SAFE_NAME
          end
          if short
            char = short.gsub(/^-/, "")
            short.raise "`short:` on `#{name.id}` must be a single character" unless char.size == 1
            short.raise "`short:` on `#{name.id}` must be a letter, digit, or `?`" unless char =~ /\A[A-Za-z0-9?]\z/
          end
          subcommand.raise "`subcommand:` on `#{name.id}` is not a valid name: #{subcommand}" if subcommand && !(subcommand =~ ::Faceplate::SAFE_NAME)

          own = FACEPLATE_BUILTINS[kind]
          ancestor = @type.ancestors.find { |a| a < ::Faceplate::Command && a.constant("FACEPLATE_BUILTINS")[kind] } unless own
          current = own || (ancestor && ancestor.constant("FACEPLATE_BUILTINS")[kind]) || defaults
          merged_flag = flag == false ? nil : flag || current[:flag]
          merged_subcommand = subcommand == false ? nil : subcommand || current[:subcommand]
          merged_short = short == false ? nil : short || current[:short]
          merged_short = defaults[:short] if flag == false && merged_short
          unless merged_flag
            short.raise "`#{name.id}`: short-only builtins aren't supported. Re-enable the flag alongside the short with `flag: #{defaults[:flag]}`." if short
            entry[:site].raise "`#{name.id}` with no arguments is a no-op here. Re-enable `flag: #{defaults[:flag]}` or set `subcommand:`." if !merged_subcommand && opts.values.all?(&.nil?)
          end
          FACEPLATE_BUILTINS[kind] = {
            flag:          merged_flag,
            short:         merged_short,
            subcommand:    merged_subcommand,
            flag_explicit: flag == nil ? own && own[:flag_explicit] : flag != false,
            site:          entry[:site],
          }
        end
      %}
    end
  end
end
