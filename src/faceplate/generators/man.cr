require "../schema"
require "../tree_walker"
require "./command_name"

module Faceplate
  module Generators
    module Man
      extend self

      def render(root : Command.class, section : Int32 = 1, command_name : String? = nil, version : String? = nil) : String
        cmd = command_name || root.faceplate_name
        path_segments = Generators.validate_command_path(
          cmd, "man",
          "the generator splices the name into roff `.TH` quoted fields unquoted, so a `\"` or whitespace breaks the macro header"
        )
        page_name = path_segments.join('-')
        schema = root.schema
        String.build do |io|
          io << ".TH " << roff_ident(page_name.upcase) << " " << section
          io << " \"\" \"" << roff_th_field(version || schema.version || "")
          io << "\" \"" << roff_th_field(page_name) << " manual\"\n"

          description = schema.description
          io << ".SH NAME\n" << roff_ident(page_name)
          io << " \\- " << roff(description.partition('\n').first) if description
          io << "\n"
          render_synopsis(io, schema, path_segments, ".SH SYNOPSIS\n")
          if description && description.includes?('\n')
            io << ".SH DESCRIPTION\n" << roff_prose(description) << "\n"
          end

          render_fields(io, schema, top_level: true)
          count = 0
          each_command(io, schema, ".SH SUBCOMMANDS\n") do |sub|
            count = TreeWalker.walk(sub.klass, path_segments + [sub.canonical], count: count) do |path, klass|
              render_subcommand_section(io, path, klass.schema)
            end
          end
          render_footer(io, schema, top_level: true)
        end
      end

      private def render_synopsis(io : IO, schema : Schema, path : Array(String), header : String)
        io << header
        schema.usage_lines(path).each do |line|
          io << ".B " << roff_ident(line) << "\n.br\n"
        end
      end

      private def each_command(io : IO, schema : Schema, header : String, &)
        return unless schema.has_subcommands?
        io << header
        schema.grouped_subcommands.each do |sec|
          if group = sec[:group]
            io << heading(group, top_level: false)
          end
          sec[:subcommands].each { |sub| yield sub }
        end
      end

      private def roff(text : String, separator = '\n') : String
        return text if text.empty?
        text.split('\n').join(separator) do |line|
          escaped = line.gsub('\\', "\\\\").gsub('`', "\\(ga")
          escaped.starts_with?('.') || escaped.starts_with?('\'') ? "\\&" + escaped : escaped
        end
      end

      private def roff_prose(text : String) : String
        roff(text, "\n.br\n")
      end

      private def roff_flat(text : String) : String
        escape_dashes(roff(Text.flatten_controls(text)))
      end

      private def escape_dashes(text : String) : String
        text.gsub('-', "\\-")
      end

      private def roff_th_field(text : String) : String
        escape_ident(roff(Text.flatten_controls(text)), quote: "\"\"")
      end

      private def escape_ident(roffed : String, quote : String = "\\(dq") : String
        escape_dashes(roffed.gsub("\\\\", "\\e")).gsub('"', quote)
      end

      private def roff_ident(text : String) : String
        escape_ident(roff(text))
      end

      private def heading(label : String, top_level : Bool) : String
        top_level ? ".SH #{roff_ident(label.upcase)}\n" : ".PP\n#{roff_ident(label)}:\n"
      end

      private def render_item(io : IO, label : String, description : String?)
        io << ".TP\n.B " << label << "\n"
        io << roff_prose(description) << "\n" if description
      end

      private def render_fields(io : IO, schema : Schema, top_level : Bool)
        arguments = schema.visible_arguments
        io << heading("Arguments", top_level) unless arguments.empty?
        arguments.each do |arg|
          render_item(io, roff_ident(arg.value_label), arg.description)
          if (choices = arg.choices) && !choices.empty?
            io << "Choices: " << choices.join(", ") { |choice| roff_ident(choice) } << "\n"
          end
          if dd = arg.default_desc
            io << "Default: " << roff_flat(dd) << "\n"
          end
        end

        schema.each_option_section do |name, rows|
          io << heading(name, top_level)
          rows.each do |row|
            if row.is_a?(ActionInfo)
              render_item(io, roff_ident(row.flag_segment), row.description)
            else
              render_option(io, row)
            end
          end
        end

        groups = schema.visible_groups
        io << heading("Groups", top_level) unless groups.empty?
        groups.each do |group|
          io << ".TP\n.B " << roff_ident(group.name) << " (" << group.require.to_s.underscore << ")\n"
          io << group.members.join(", ") { |member| roff_ident(schema.display_label_for(member)) } << "\n"
        end
      end

      private def render_option(io : IO, opt : FieldInfo)
        flag = opt.flag_text { |text| roff(text) }
        render_item(io, escape_ident(flag), opt.description)
        opt.each_marker do |kind, value|
          case kind
          in .env?      then io << "(env: " << roff_flat(value) << ")\n"
          in .default?  then io << "(default: " << roff_flat(value) << ")\n"
          in .required? then io << "(required)\n"
          end
        end
        if neg = opt.negation
          io << ".TP\n.B " << escape_ident("--#{roff(neg)}") << "\n"
          io << "Disable " << escape_dashes("--#{roff(opt.long)}") << "\n"
        end
      end

      private def render_footer(io : IO, schema : Schema, top_level : Bool)
        examples = schema.examples
        io << heading("Examples", top_level) unless examples.empty?
        examples.join(io, ".PP\n") do |ex|
          io << ".EX\n" << escape_dashes(roff(ex.command)) << "\n.EE\n"
          ex.description.try { |desc| io << roff_prose(desc) << "\n" }
        end
        if ep = schema.epilog
          io << heading("Notes", top_level) << roff_prose(ep) << "\n"
        end
      end

      private def render_subcommand_section(io : IO, path : Array(String), schema : Schema)
        io << ".SS " << roff_ident(path.join(' ')) << "\n"
        schema.description.try { |desc| io << roff_prose(desc) << "\n" }
        render_synopsis(io, schema, path, ".PP\nSynopsis:\n")
        render_fields(io, schema, top_level: false)
        each_command(io, schema, ".PP\nCommands:\n") do |sub|
          label = roff_ident(sub.canonical)
          aliases = sub.aliases
          label += " (aliases: #{aliases.join(", ") { |a| roff_ident(a) }})" unless aliases.empty?
          render_item(io, label, sub.description)
        end
        render_footer(io, schema, top_level: false)
      end
    end
  end
end
