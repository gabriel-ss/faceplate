require "../command"

module Faceplate
  abstract class Command
    {% for kind in [:description, :epilog, :banner] %}
      macro {{ kind.id }}(text)
        __faceplate_prose({{ kind }}, \{{ text }})
      end
    {% end %}

    # Shared body of `description` / `epilog` / `banner`: a once-only `self.faceplate_<kind>` override.
    private macro __faceplate_prose(kind, text)
      {%
        marker = "FACEPLATE_#{kind.id.upcase}_DECLARED"
        raise "`#{kind.id}` is declared more than once on `#{@type}` — a command has a single #{kind.id}. Remove the extra declaration." if @type.has_constant?(marker)
        if text.is_a?(StringLiteral)
          raise "`#{kind.id}` is empty — pass non-empty text or drop the macro." if text.empty?
          if kind == :banner
            raise "`banner` literal contains control characters other than `\\n` and ANSI escapes (`\\e`) — remove them." if text =~ /[\x00-\x09\x0b-\x1a\x1c-\x1f\x7f]/
          else
            raise "`#{kind.id}` text contains control characters (other than `\\n`) — these break help / docs / man rendering. Strip them or use `\\n` for line breaks." if text =~ /[\x00-\x09\x0b-\x1f\x7f]/
          end
        end
      %}
      {{ marker.id }} = true

      def self.faceplate_{{ kind.id }} : String?
        {{ text }}
      end
    end

    macro example(command, description = nil)
      {%
        raise "`example` command must be a String literal (got `#{command}` :: #{command.class_name})" unless command.is_a?(StringLiteral)
        raise "`example` command is empty — pass the invocation, e.g. `example \"deploy --env prod\"`." if command.empty?
        raise "`example` command contains control characters — an example is a single-line invocation." if command =~ /[\x00-\x1f\x7f]/
        raise "`example` description contains control characters (other than `\\n`)." if description.is_a?(StringLiteral) && description =~ /[\x00-\x09\x0b-\x1f\x7f]/
        tag = @type.name.gsub(/_/, "_u").gsub(/::/, "_c")
        resolver = "__faceplate_example_#{tag}_#{FACEPLATE_EXAMPLES.size}"
        FACEPLATE_EXAMPLES << {resolver: resolver}
      %}

      def self.{{ resolver.id }} : ::Faceplate::ExampleInfo
        ::Faceplate::ExampleInfo.new({{ command }}, ({{ description }}).presence)
      end
    end

    private UNSAFE_VERSION = /["\\]/

    private def self.__faceplate_version(value : ::String) : ::String
      raise ::ArgumentError.new("`version` is empty") if value.empty?
      if value.matches?(::Faceplate::CONTROL_CHARS_PATTERN) || value.matches?(UNSAFE_VERSION)
        raise ::ArgumentError.new("`version` contains control characters or a quote or backslash")
      end
      value
    end

    macro version(value)
      {%
        raise "`version` is declared more than once on `#{@type}` — a command has a single version. Remove the extra declaration." if @type.has_constant?("FACEPLATE_VERSION_DECLARED")
        if value.is_a?(StringLiteral)
          raise "`version` is empty — pass a non-empty version or drop the macro." if value.empty?
          raise "`version` literal #{value} contains control characters or `\"` / `\\`. Pick a version without those characters." if value =~ ::Faceplate::CONTROL_CHARS_PATTERN || value =~ ::Faceplate::Command.constant("UNSAFE_VERSION")
        elsif value != :auto && value.class_name.ends_with?("Literal")
          raise "`version` argument must be `:auto` or a String expression (got `#{value}` :: #{value.class_name})"
        end
      %}
      FACEPLATE_VERSION_DECLARED = true

      def self.faceplate_version : ::String?
        {% if value == :auto %}
          ::Faceplate.parse_shard_version(
            "shard.yml",
            {{ "#{__DIR__}/../../../../../shard.yml" }},
            {{ "#{__DIR__}/../../../shard.yml" }},
          )
        {% elsif value.is_a?(StringLiteral) %}
          {{ value }}
        {% else %}
          __faceplate_version({{ value }})
        {% end %}
      end
    end

    macro name(value)
      {%
        raise "`name` argument must be a String literal (got `#{value}` :: #{value.class_name}) — constants and other expressions are rejected because collision checks and code generation operate on the literal value" unless value.is_a?(StringLiteral)
        raise "`name \"__faceplate_complete\"` is reserved by the framework (the completion-protocol verb). Pick a different name." if value == "__faceplate_complete"
        raise "`name` is empty — pass a non-empty command name or drop the macro to use the class-derived name" if value.empty?
        raise "`name #{value}` must match [A-Za-z0-9._][A-Za-z0-9._-]*. Command names splice raw into shell completion scripts, usage lines, and Markdown — characters outside this set break at least one of those surfaces." unless value =~ ::Faceplate::SAFE_NAME
        raise "`name` is declared more than once on `#{@type}` — a command has a single name. Remove the extra declaration." if @type.has_constant?("FACEPLATE_NAME_OVERRIDE")
      %}
      FACEPLATE_NAME_OVERRIDE = {{ value }}

      def self.faceplate_name : String
        {{ value }}
      end
    end

    macro aliases(*values)
      {%
        values.each do |v|
          raise "`aliases` argument must be a String literal (got `#{v}` :: #{v.class_name}) — constants and other expressions are rejected because collision checks operate on the literal value" unless v.is_a?(StringLiteral)
          raise "`aliases` entry is empty" if v.empty?
          raise "`aliases` entry `#{v}` must not start with `-` — that's the option-token prefix" if v.starts_with?("-")
          raise "`aliases` entry `#{v}` is reserved by the framework (completion-protocol verb)" if v == "__faceplate_complete"
          raise "`aliases` entry #{v} must match [A-Za-z0-9._][A-Za-z0-9._-]*. Aliases appear raw in usage lines, help / docs / man / completion output, and the matcher — non-identifier characters break at least one of those." unless v =~ ::Faceplate::SAFE_NAME
        end
        raise "`aliases` is declared more than once on `#{@type}` — pass every alias to a single `aliases` call. Remove the extra declaration." if @type.has_constant?("FACEPLATE_ALIASES_OVERRIDE")
      %}
      FACEPLATE_ALIASES_OVERRIDE = [{{ values.splat }}] of String

      def self.faceplate_aliases : Array(String)
        [{{ values.splat }}] of String
      end
    end
  end
end
