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
        __faceplate_builtin_config({{ kind.symbolize }}, \{{ opts.double_splat }})
      end
    {% end %}

    private macro __faceplate_builtin_config(kind, **opts)
      {%
        name = "builtin_#{kind.id}"
        defaults = ::Faceplate::Command::BUILTIN_KINDS[kind]
        opts.each do |key, value|
          raise "unknown kwarg `#{key}:` on `#{name.id}` (valid: flag, short, subcommand)" unless %w[flag short subcommand].includes?(key.stringify)
          raise "`#{key}:` on `#{name.id}` must be a String literal or `false`" if value && !value.is_a?(StringLiteral)
          raise "`#{key}:` on `#{name.id}` can't be an empty string" if value && value.empty?
        end
        flag = opts[:flag]
        short = opts[:short]
        subcommand = opts[:subcommand]
        if flag
          long = flag.gsub(/^--/, "")
          raise "`flag:` on `#{name.id}` looks like a short flag; use `short:` for aliases" if long.starts_with?("-")
          raise "`flag:` on `#{name.id}` is not a valid flag name: #{flag}" unless long =~ ::Faceplate::SAFE_NAME
        end
        if short
          char = short.gsub(/^-/, "")
          raise "`short:` on `#{name.id}` must be a single character" unless char.size == 1
          raise "`short:` on `#{name.id}` must be a letter, digit, or `?`" unless char =~ /\A[A-Za-z0-9?]\z/
        end
        raise "`subcommand:` on `#{name.id}` is not a valid name: #{subcommand}" if subcommand && !(subcommand =~ ::Faceplate::SAFE_NAME)

        own = FACEPLATE_BUILTINS[kind]
        ancestor = @type.ancestors.find { |a| a < ::Faceplate::Command && a.constant("FACEPLATE_BUILTINS")[kind] } unless own
        current = own || (ancestor && ancestor.constant("FACEPLATE_BUILTINS")[kind]) || defaults
        merged_flag = flag == false ? nil : flag || current[:flag]
        merged_subcommand = subcommand == false ? nil : subcommand || current[:subcommand]
        merged_short = short == false ? nil : short || current[:short]
        merged_short = defaults[:short] if flag == false && merged_short
        unless merged_flag
          raise "`#{name.id}`: short-only builtins aren't supported. Re-enable the flag alongside the short with `flag: #{defaults[:flag]}`." if short
          raise "`#{name.id}` with no arguments is a no-op here. Re-enable `flag: #{defaults[:flag]}` or set `subcommand:`." if !merged_subcommand && opts.values.all?(&.nil?)
        end
        FACEPLATE_BUILTINS[kind] = {
          flag:          merged_flag,
          short:         merged_short,
          subcommand:    merged_subcommand,
          flag_explicit: flag == nil ? own && own[:flag_explicit] : flag != false,
        }
      %}
    end
  end
end
