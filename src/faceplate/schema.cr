require "./names"
require "./action_context"

private macro copy_getter(field)
  @{{field.var}} : {{field.type}}

  def {{field.var}} : {{field.type}}
    @{{field.var}}.dup
  end
end

module Faceplate
  # Compile-time description of an option, argument, or flag.
  struct FieldInfo
    enum Kind
      Option
      Argument
    end

    getter kind : Kind
    getter name : String
    getter type_name : String
    getter? has_default : Bool
    getter default_desc : String?
    getter section : String?
    getter short : String?
    getter long : String
    copy_getter aliases : Array(String)
    getter env : String?
    getter env_split : String?
    getter description : String?
    getter value_name : String?
    getter? hidden : Bool
    copy_getter choices : Array(String)?
    copy_getter key_choices : Array(String)?
    getter? hash : Bool
    getter? time : Bool
    getter? path : Bool
    getter? multi : Bool
    getter? passthrough : Bool
    getter? switch : Bool
    getter? required : Bool
    getter negation : String?
    getter? accumulate : Bool
    copy_getter requires : Array(String)
    getter? dynamic_completion : Bool
    enum BuiltinKind
      Help
      Version
      Completion
      Man
      Docs
    end

    getter builtin_kind : BuiltinKind?

    def initialize(
      *,
      @kind : Kind,
      @name : String,
      @type_name : String,
      @has_default : Bool,
      @default_desc : String? = nil,
      @section : String? = nil,
      @short : String? = nil,
      long : String? = nil,
      aliases : Array(String)? = nil,
      @env : String? = nil,
      @env_split : String? = nil,
      @description : String? = nil,
      @value_name : String? = nil,
      @hidden : Bool = false,
      @choices : Array(String)? = nil,
      @key_choices : Array(String)? = nil,
      @hash : Bool = false,
      @time : Bool = false,
      @path : Bool = false,
      @multi : Bool = false,
      @passthrough : Bool = false,
      @switch : Bool = false,
      @required : Bool = false,
      @negation : String? = nil,
      @accumulate : Bool = false,
      requires : Array(String)? = nil,
      @dynamic_completion : Bool = false,
      @builtin_kind : BuiltinKind? = nil,
    )
      @long = long || ::Faceplate::Names.kebab(@name)
      @aliases = aliases || [] of String
      @requires = requires || [] of String
    end

    def has_alias?(name : String) : Bool
      @aliases.includes?(name)
    end

    delegate option?, argument?, to: kind

    protected def each_requirement(& : String ->) : Nil
      @requires.each { |name| yield name }
    end

    def parameterless?
      switch? || accumulate?
    end

    def value_label : String
      label = value_name || name.upcase
      label += "..." if multi?
      label
    end

    def count_hint(long_name : String, char : Char? = nil) : String
      if key = char || short.try(&.[0]?)
        "-#{key}#{key}#{key}"
      else
        "--#{long_name} --#{long_name} --#{long_name}"
      end
    end

    def value_suffix(& : String -> String) : String
      return "..." if accumulate?
      String.build do |io|
        unless switch?
          if hash?
            keys = @key_choices
            io << '=' << (keys && !keys.empty? ? keys.join('|') { |key| yield key } : "KEY")
          end
          io << '='
          if label = value_name
            io << yield label
          elsif (values = @choices) && !values.empty?
            io << values.join('|') { |value| yield value }
          else
            io << yield(hash? ? "VAL" : long.gsub('-', '_').upcase)
          end
        end
        io << "..." if multi?
      end
    end

    def flag_text(& : String -> String) : String
      String.build do |io|
        short.try &.each_char { |c| io << yield("-#{c}") << ", " }
        suffix = value_suffix { |text| yield text }
        io << "--" << yield(long) << suffix
        @aliases.each { |name| io << ", --" << yield(name) << suffix }
      end
    end

    def flag_segment(pad_short : Bool = false) : String
      text = flag_text { |s| s }
      if neg = negation
        text += " / --#{neg}"
      end
      pad_short && short.nil? ? "    #{text}" : text
    end

    enum Marker
      Env
      Default
      Required
    end

    def each_marker(& : Marker, String ->) : Nil
      if e = env
        yield Marker::Env, e
      end
      if dd = default_desc
        yield Marker::Default, dd
      elsif required?
        yield Marker::Required, ""
      end
    end
  end

  # A constraint group declared via the `group` macro.
  struct GroupInfo
    enum Require
      AtMostOne
      ExactlyOne
      AtLeastOne
      Together
    end

    getter name : String
    getter require : Require
    copy_getter members : Array(String)

    def initialize(@name : String, @require : Require, @members : Array(String))
    end

    def empty? : Bool
      @members.empty?
    end
  end

  # A flag-shaped action with no backing field.
  struct ActionInfo
    getter name : String
    getter flag : String?
    getter short : String?
    getter description : String?
    getter? hidden : Bool
    getter? builtin : Bool
    getter early_handler : Proc(ActionContext, Nil)?

    def initialize(
      @name : String,
      @flag : String?,
      @short : String?,
      @description : String? = nil,
      @hidden : Bool = false,
      @builtin : Bool = false,
      @early_handler : Proc(ActionContext, Nil)? = nil,
    )
    end

    def early? : Bool
      !@early_handler.nil?
    end

    def flag_segment(pad_short : Bool = false) : String
      parts = [short.try { |s| "-#{s}" }, flag.try { |f| "--#{f}" }]
      text = parts.compact.join(", ")
      pad_short && short.nil? ? "    #{text}" : text
    end
  end

  # A registered child command and its presentation metadata.
  struct SubcommandInfo
    getter klass : ::Faceplate::Command.class
    getter canonical : String
    copy_getter aliases : Array(String)
    getter description : String?
    getter group : String?

    def initialize(
      @klass : ::Faceplate::Command.class,
      @canonical : String,
      @aliases : Array(String),
      @description : String? = nil,
      @group : String? = nil,
    )
    end

    def has_alias?(name : String) : Bool
      @aliases.includes?(name)
    end

    protected def self.resolve(klass : Command.class, name : String?, aliases : Array(String), group : String?,
                               description : String? = nil) : self
      canonical = name || klass.faceplate_name
      names = (aliases + klass.faceplate_aliases).uniq!
      names.delete(canonical)
      new(klass, canonical, names, (description || klass.faceplate_description).presence, group)
    end

    def class_name : String
      klass.name
    end
  end

  # A command example with optional prose.
  record ExampleInfo, command : String, description : String? = nil

  # Memoized compile-time schema for a command class.
  struct Schema
    getter command_name : String
    getter description : String?
    getter version : String?
    getter epilog : String?
    getter banner : String?
    copy_getter examples : Array(ExampleInfo)
    copy_getter aliases : Array(String)
    copy_getter fields : Array(FieldInfo)
    copy_getter groups : Array(GroupInfo)
    copy_getter subcommands : Array(SubcommandInfo)
    copy_getter actions : Array(ActionInfo)
    getter? has_own_call : Bool
    getter passthrough_index : Int32?

    def initialize(
      *,
      @command_name : String,
      @description : String? = nil,
      @version : String? = nil,
      @epilog : String? = nil,
      @banner : String? = nil,
      @examples : Array(ExampleInfo) = [] of ExampleInfo,
      @aliases : Array(String) = [] of String,
      @fields : Array(FieldInfo) = [] of FieldInfo,
      @groups : Array(GroupInfo) = [] of GroupInfo,
      @subcommands : Array(SubcommandInfo) = [] of SubcommandInfo,
      @actions : Array(ActionInfo) = [] of ActionInfo,
      @has_own_call : Bool = true,
    )
      positional = 0
      @fields.each do |field|
        next unless field.argument?
        if field.passthrough?
          @passthrough_index = positional
          break
        end
        positional += 1
      end
    end

    def usage_lines(path : Array(String)) : Array(String)
      prefix = path.join(' ')
      usage = prefix
      if @fields.any? { |f| f.option? && !f.hidden? } || @actions.any? { |a| !a.hidden? }
        usage += " [OPTIONS]"
      end
      if has_subcommands?
        return [usage, "#{prefix} COMMAND [ARGS...]"] if has_own_call?
        return ["#{usage} COMMAND [ARGS...]"]
      end
      args = visible_arguments.join do |arg|
        arg.required? ? " <#{arg.value_label}>" : " [#{arg.value_label}]"
      end
      [usage + args]
    end

    def visible_options : Array(FieldInfo)
      @fields.select { |f| f.option? && !f.hidden? }
    end

    def option_sections : Array(NamedTuple(section: String?, options: Array(FieldInfo)))
      groups = visible_options.group_by(&.section)
      default = groups.delete(nil)
      sections = groups.map { |name, options| {section: name, options: options} }
      if default || @actions.any? { |action| !action.hidden? }
        sections.unshift({section: nil, options: default || [] of FieldInfo})
      end
      sections
    end

    def each_option_section(&) : Nil
      option_sections.each do |section|
        name = section[:section]
        options = section[:options]
        yield name || "Options", name ? options : visible_actions + options
      end
    end

    def visible_groups : Array(GroupInfo)
      @groups.reject(&.empty?)
    end

    def display_label_for(name : String) : String
      field = find_by_name(name)
      return "--#{::Faceplate::Names.kebab(name)}" unless field
      field.argument? ? "<#{field.value_label}>" : "--#{field.long}"
    end

    def each_field(& : FieldInfo ->) : Nil
      @fields.each { |field| yield field }
    end

    def each_subcommand(& : SubcommandInfo ->) : Nil
      @subcommands.each { |info| yield info }
    end

    protected def each_group(& : GroupInfo ->) : Nil
      @groups.each { |group| yield group }
    end

    def grouped_subcommands : Array(NamedTuple(group: String?, subcommands: Array(SubcommandInfo)))
      groups = @subcommands.group_by(&.group)
      default = groups.delete(nil)
      sections = groups.map { |name, commands| {group: name, subcommands: commands} }
      sections.unshift({group: nil, subcommands: default}) if default
      sections
    end

    def find_subcommand(raw : String) : SubcommandInfo?
      @subcommands.find { |s| s.canonical == raw || s.has_alias?(raw) }
    end

    def has_subcommands? : Bool
      !@subcommands.empty?
    end

    def has_actions? : Bool
      !@actions.empty?
    end

    def visible_actions : Array(ActionInfo)
      @actions.reject(&.hidden?)
    end

    def find_action_by_flag(name : String) : ActionInfo?
      @actions.find { |a| a.flag == name }
    end

    def find_action_by_short(ch : Char) : ActionInfo?
      @actions.find { |a| (s = a.short) && s.size == 1 && s[0] == ch }
    end

    def arguments : Array(FieldInfo)
      @fields.select(&.argument?)
    end

    def visible_arguments : Array(FieldInfo)
      @fields.select { |f| f.argument? && !f.hidden? }
    end

    def options : Array(FieldInfo)
      @fields.select(&.option?)
    end

    def find_by_name(name : String) : FieldInfo?
      @fields.find { |field| field.name == name }
    end

    def find_by_long(name : String) : FieldInfo?
      @fields.find { |field| field.option? && (field.long == name || field.has_alias?(name)) }
    end

    def find_by_negation(name : String) : FieldInfo?
      @fields.find { |field| field.option? && field.negation == name }
    end

    def find_by_short(ch : Char) : FieldInfo?
      @fields.find { |field| field.option? && field.short.try(&.includes?(ch)) }
    end

    def owns_long?(name : String) : Bool
      !!(find_by_long(name) || find_by_negation(name) || find_action_by_flag(name))
    end

    def owns_short?(ch : Char) : Bool
      !!(find_by_short(ch) || find_action_by_short(ch))
    end

    def all_visible_long_names : Array(String)
      names = [] of String
      visible_options.each do |opt|
        names << opt.long
        names.concat(opt.aliases)
        opt.negation.try { |neg| names << neg }
      end
      visible_actions.each { |action| action.flag.try { |flag| names << flag } }
      names
    end
  end
end
