require "colorize"
require "../command"
require "../schema"

module Faceplate
  abstract class Command
    def self.format_help : String
      schema = self.schema
      format_help(schema, [schema.command_name])
    end

    def self.format_help(
      schema : Schema,
      path : Array(String),
      version : String? = nil,
    ) : String
      String.build do |io|
        if banner = format_banner(schema, path)
          io << banner << "\n\n"
        end
        io << format_header(schema, path, version) << "\n"
        if desc = format_description(schema, path)
          io << "\n" << desc << "\n"
        end
        io << "\n" << format_usage(schema, path) << "\n"
        {
          format_arguments(schema, path),
          format_options(schema, path),
          format_groups(schema, path),
          format_commands(schema, path),
          format_examples(schema, path),
          format_epilog(schema, path),
        }.each do |section|
          io << "\n" << section unless section.nil?
        end
      end
    end

    def self.format_banner(schema : Schema, path : Array(String)) : String?
      return unless banner = schema.banner
      ::Colorize.enabled? ? banner : Style.strip_ansi(banner)
    end

    def self.format_examples(schema : Schema, path : Array(String)) : String?
      examples = schema.examples
      return if examples.empty?
      String.build do |io|
        io << "Examples:".colorize.bold << "\n"
        examples.each do |ex|
          io << "  " << Text.flatten_controls(ex.command).colorize.cyan << "\n"
          if d = ex.description
            io << "    " << indent_continuation(d, 4) << "\n"
          end
        end
      end
    end

    def self.format_epilog(schema : Schema, path : Array(String)) : String?
      schema.epilog.try { |epilog| "#{indent_continuation(epilog, 2)}\n" }
    end

    def self.format_header(
      schema : Schema,
      path : Array(String),
      version : String? = nil,
    ) : String
      String.build do |io|
        io << path.join(' ').colorize.bold
        if version = version || schema.version
          io << " " << Text.flatten_controls(version).colorize.dim
        end
      end
    end

    def self.format_description(schema : Schema, path : Array(String)) : String?
      return unless desc = schema.description
      indent_continuation(desc, 2) unless desc.empty?
    end

    def self.format_usage(schema : Schema, path : Array(String)) : String
      schema.usage_lines(path).each.with_index.join('\n') do |(line, i)|
        "#{(i == 0 ? "Usage:" : "   or:").colorize.bold} #{line}"
      end
    end

    def self.format_arguments(schema : Schema, path : Array(String)) : String?
      visible = schema.visible_arguments
      return if visible.empty?
      String.build do |io|
        io << "Arguments:".colorize.bold << "\n"
        visible.each do |arg|
          choices = arg.choices
          choice_marker = "[#{choices.join('|')}]" if choices && !choices.empty?
          default = arg.default_desc.try { |text| default_marker(text) }
          markers = {choice_marker, default}.each.reject(Nil).join(' ').presence
          render_labeled_row(io, "  #{arg.value_label}", arg.description, LABEL_COLUMN_WIDTH, :cyan, markers)
        end
      end
    end

    OPTIONS_FLAG_WIDTH = 36

    LABEL_COLUMN_WIDTH = 24

    private def self.default_marker(text : String) : String
      "[default: #{Text.flatten_controls(text)}]"
    end

    private def self.indent_continuation(text : String, indent : Int32) : String
      return text unless text.includes?('\n')
      text.gsub('\n', "\n#{" " * indent}")
    end

    def self.format_options(schema : Schema, path : Array(String)) : String?
      String.build do |io|
        schema.each_option_section do |name, rows|
          io << "\n" unless io.empty?
          io << "#{name}:".colorize.bold << "\n"
          rows.each do |row|
            label = "  #{row.flag_segment(pad_short: true)}"
            markers = option_markers(row) if row.is_a?(FieldInfo)
            render_labeled_row(io, label, row.description, OPTIONS_FLAG_WIDTH, :cyan, markers)
          end
        end
      end.presence
    end

    private def self.option_markers(opt : FieldInfo) : String?
      String.build do |io|
        opt.each_marker do |kind, value|
          io << ' ' unless io.empty?
          io << case kind
          in .env?      then "[env: #{value}]"
          in .default?  then default_marker(value)
          in .required? then "(required)"
          end
        end
      end.presence
    end

    private def self.render_labeled_row(io : IO, label : String, desc : String?, width : Int32, color : Symbol, markers : String? = nil) : Nil
      if !desc && !markers
        io << label.colorize(color)
      elsif label.size > width
        io << label.colorize(color) << "\n" << (" " * width)
      else
        io << label.ljust(width).colorize(color)
      end
      io << ' ' << indent_continuation(desc, width + 1) if desc
      io << ' ' << markers.colorize.dim if markers
      io << "\n"
    end

    private def self.render_command_row(io : IO, sub : SubcommandInfo, indent : Int32) : Nil
      label = "#{" " * indent}#{sub.canonical}"
      aliases = sub.aliases
      label += " (#{aliases.join(", ")})" unless aliases.empty?
      render_labeled_row(io, label, sub.description, LABEL_COLUMN_WIDTH, :green)
    end

    def self.format_groups(schema : Schema, path : Array(String)) : String?
      groups = schema.visible_groups
      return if groups.empty?
      String.build do |io|
        io << "Groups:".colorize.bold << "\n"
        groups.each do |group|
          io << "  " << group.name.colorize(:yellow)
          io << " (#{group.require.to_s.underscore})"
          io << ": " << group.members.join(", ") { |member| schema.display_label_for(member) } << "\n"
        end
      end
    end

    def self.format_commands(schema : Schema, path : Array(String)) : String?
      return unless schema.has_subcommands?
      String.build do |io|
        io << "Commands:".colorize.bold << "\n"
        schema.grouped_subcommands.each_with_index do |sec, i|
          if name = sec[:group]
            io << "\n" if i > 0
            io << "  " << "#{name}:".colorize.bold << "\n"
          end
          sec[:subcommands].each { |sub| render_command_row(io, sub, name ? 4 : 2) }
        end
      end
    end
  end
end
