require "../schema"
require "../tree_walker"
require "./command_name"

module Faceplate
  module Generators
    module Docs
      extend self

      def render(root : Command.class, command_name : String? = nil, version : String? = nil) : String
        cmd = command_name || root.faceplate_name
        path_segments = Generators.validate_command_path(
          cmd, "docs",
          "the generator splices the name into Markdown headings and anchors"
        )
        schema = root.schema
        String.build do |io|
          io << "# " << md_text(cmd)
          if v = version || schema.version
            io << " v" << md_text(Text.flatten_controls(v))
          end
          io << "\n\n"
          render_body(io, schema, path_segments, "##")

          count = 0
          schema.grouped_subcommands.each do |sec|
            sec[:subcommands].each do |sub|
              count = TreeWalker.walk(sub.klass, path_segments + [sub.canonical], count: count) do |path, klass|
                io << "<a name=\"" << anchor(path) << "\"></a>\n\n"
                io << "## " << md_text(path.join(' ')) << "\n\n"
                render_body(io, klass.schema, path, "###")
              end
            end
          end
        end
      end

      private def render_body(io : IO, schema : Schema, path : Array(String), heading : String)
        schema.description.try { |desc| io << md_text(desc) << "\n\n" }
        io << heading << " Usage\n\n"
        code_block(io, schema.usage_lines(path).join('\n'))
        render_arguments_block(io, schema, heading)
        render_options_block(io, schema, heading)
        render_groups_block(io, schema, heading)
        render_commands_list(io, schema, path, heading) if schema.has_subcommands?
        examples = schema.examples
        io << heading << " Examples\n\n" unless examples.empty?
        examples.each do |ex|
          code_block(io, ex.command, "sh")
          ex.description.try { |desc| io << md_text(desc) << "\n\n" }
        end
        schema.epilog.try { |epilog| io << md_text(epilog) << "\n\n" }
      end

      private def code_block(io : IO, text : String, language : String = "")
        fence = code_fence(text, 3)
        io << fence << language << "\n" << text << "\n" << fence << "\n\n"
      end

      private def render_arguments_block(io : IO, schema : Schema, heading : String)
        visible = schema.visible_arguments
        return if visible.empty?
        io << heading << " Arguments\n\n"
        visible.each do |arg|
          io << "- " << md_inline(arg.value_label)
          render_list_description(io, arg.description)
          if (choices = arg.choices) && !choices.empty?
            io << " (one of: " << choices.join(", ") { |choice| md_inline(choice) } << ")"
          end
          if dd = arg.default_desc
            io << " (default: " << md_inline(Text.flatten_controls(dd)) << ")"
          end
          io << "\n"
        end
        io << "\n"
      end

      # Single-char, non-interacting replacements, so one `gsub` pass suffices.
      private MD_ESCAPES = {
        '\\' => "\\\\", '&' => "&amp;", '<' => "&lt;", '>' => "&gt;", '|' => "\\|",
        '`' => "\\`", '*' => "\\*", '_' => "\\_", '[' => "\\[", '~' => "\\~",
      }

      private def md_cell(text : String) : String
        Text.flatten_controls(text.gsub(MD_ESCAPES))
      end

      private def render_list_description(io : IO, text : String?)
        io << " — " << md_text(text.gsub(/[\r\n]+/, " ")) if text
      end

      private def md_text(text : String) : String
        text.gsub(MD_ESCAPES).split(/\r\n?|\n/).join('\n') do |raw_line|
          line = raw_line.sub(/\A(?: {4}|\t)[ \t]*/, "   ")
          marker = line.match(/\A( {0,3})(=+|-+)[ \t]*\z/) ||
                   line.match(/\A( {0,3})([#\-+])/) ||
                   line.match(/\A( {0,3}\d+)([.)])(?=[ \t]|\z)/)
          marker ? "#{marker[1]}\\#{marker[2]}#{marker.post_match}" : line
        end
      end

      private def code_fence(text : String, min : Int32) : String
        width = min
        text.scan(/`+/) { |run| width = Math.max(width, run[0].size + 1) }
        "`" * width
      end

      private def md_inline(text : String) : String
        return "" if text.empty?
        fence = code_fence(text, 1)
        edge = {'`', ' '}
        pad = (edge.includes?(text[0]) || edge.includes?(text[-1])) ? " " : ""
        "#{fence}#{pad}#{text}#{pad}#{fence}"
      end

      private def md_table_code_span(text : String) : String
        cleaned = Text.flatten_controls(text).gsub('|', "\\|")
        md_inline(cleaned)
      end

      private def render_options_block(io : IO, schema : Schema, heading : String)
        schema.each_option_section do |name, rows|
          io << heading << " " << md_text(name) << "\n\n"
          io << "| Flag | Description |\n| --- | --- |\n"
          rows.each do |row|
            desc = md_cell(row.description || "")
            io << "| " << md_table_code_span(row.flag_segment) << " | " << desc
            if row.is_a?(FieldInfo)
              separator = desc.empty? ? "" : " "
              row.each_marker do |kind, value|
                io << separator << case kind
                in .env?      then "(env: #{md_table_code_span(value)})"
                in .default?  then "(default: #{md_table_code_span(value)})"
                in .required? then "(required)"
                end
                separator = " "
              end
            end
            io << " |\n"
          end
          io << "\n"
        end
      end

      private def render_commands_list(io : IO, schema : Schema, base_path : Array(String), heading : String)
        io << heading << " Commands\n\n"
        schema.grouped_subcommands.each do |sec|
          if group = sec[:group]
            io << "**" << md_text(group) << "**\n\n"
          end
          sec[:subcommands].each do |sub|
            io << "- [" << md_inline(sub.canonical) << "](#" << anchor(base_path + [sub.canonical]) << ")"
            aliases = sub.aliases
            io << " (aliases: " << aliases.join(", ") { |a| md_inline(a) } << ")" unless aliases.empty?
            render_list_description(io, sub.description)
            io << "\n"
          end
          io << "\n"
        end
      end

      private def render_groups_block(io : IO, schema : Schema, heading : String)
        groups = schema.visible_groups
        return if groups.empty?
        io << heading << " Groups\n\n"
        groups.each do |group|
          io << "- " << md_inline(group.name) << " (`" << group.require.to_s.underscore << "`): "
          io << group.members.join(", ") { |member| md_inline(schema.display_label_for(member)) } << "\n"
        end
        io << "\n"
      end

      private ANCHOR_ESCAPES = {'_' => "_u", '-' => "_d"}

      # Segments are SAFE_NAME-validated, so the escaped result needs no further sanitizing.
      private def anchor(path : Array(String)) : String
        path.join('-', &.gsub(ANCHOR_ESCAPES))
      end
    end
  end
end
