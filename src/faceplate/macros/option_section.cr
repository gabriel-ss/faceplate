require "../command"

module Faceplate
  abstract class Command
    macro option_section(label, &block)
      {%
        raise "`option_section` label must be a String literal (got `#{label}` :: #{label.class_name}) — `option_section \"Global\" do ... end`" unless label.is_a?(StringLiteral)
        raise "`option_section` label is empty — pass a non-empty section name" if label.empty?
        raise "`option_section` label #{label.stringify} contains control characters — these break help / docs / man section headings" if label =~ ::Faceplate::CONTROL_CHARS_PATTERN
        option_section_reserved = %w[usage synopsis description name arguments options groups commands subcommands examples notes]
        raise "`option_section #{label}` matches a built-in section heading (case-insensitive) — it would render a second `#{label}` section (in man, a duplicate `.SH #{label.upcase.id}`). Reserved: Usage, Synopsis, Description, Name, Arguments, Options, Groups, Commands, Subcommands, Examples, Notes. Pick a distinct label." if option_section_reserved.includes?(label.downcase)
        raise "`option_section #{label}` requires a block of option declarations: `option_section #{label} do ... end`" unless block
        raise "`option_section #{label}` block takes no arguments (got #{block.args.size}: #{block.args.splat})" unless block.args.empty?

        # Nesting is rejected here, so the open section is always the stack's last entry; the pop nils it.
        if active = FACEPLATE_SECTION_STACK.last
          raise "`option_section #{label}` is nested inside `option_section #{active}` — nested sections aren't supported. Declare each `option_section ... do ... end` as a sibling at the top level of the command body."
        end
        FACEPLATE_SECTION_STACK << label
      %}

      {{ block.body }}
      __faceplate_section_pop
    end

    # A separate call so it runs after the body's options have read the open section.
    private macro __faceplate_section_pop
      {% FACEPLATE_SECTION_STACK[-1] = nil %}
    end
  end
end
