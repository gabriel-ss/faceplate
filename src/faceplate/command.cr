require "./annotations"
require "./errors"
require "./names"
require "./parsable"
require "./schema"
require "./sources/source"
require "./text"
require "./types"

module Faceplate
  abstract class Command
    @@_schema_cache : ::Faceplate::Schema? = nil

    FACEPLATE_MERGED_VALIDATORS     = [] of Nil
    FACEPLATE_MERGED_ACTION_NAMES   = [] of Nil
    FACEPLATE_MERGED_HOOKS_BEFORE   = [] of Nil
    FACEPLATE_MERGED_HOOKS_AFTER    = [] of Nil
    FACEPLATE_MERGED_HOOKS_ON_ERROR = [] of Nil

    macro inherited
      {% if !@type.type_vars.empty? %}
        {% raise "`#{@type}` can't be a generic Faceplate::Command subclass (type parameters: #{@type.type_vars.map(&.stringify).join(", ").id}). Generic command classes emit invalid code and crash the compiler; declare a concrete class instead." %}
      {% end %}

      FACEPLATE_GROUPS = {} of Nil => Nil
      FACEPLATE_GROUP_STACK    = [] of Nil
      FACEPLATE_SECTION_STACK  = [] of Nil
      FACEPLATE_SUBCOMMANDS    = [] of Nil
      FACEPLATE_PENDING_SUBCOMMANDS = [] of Nil
      FACEPLATE_HOOKS_BEFORE   = [] of Nil
      FACEPLATE_HOOKS_AFTER    = [] of Nil
      FACEPLATE_HOOKS_ON_ERROR = [] of Nil
      FACEPLATE_ACTIONS = [] of Nil
      FACEPLATE_EXAMPLES = [] of Nil
      FACEPLATE_CLAIMED_LONGS  = {} of Nil => Nil
      FACEPLATE_CLAIMED_SHORTS = {} of Nil => Nil
      FACEPLATE_VARIADIC_ARG_DECLARED = [] of Nil
      FACEPLATE_OPTIONAL_ARG_DECLARED = [] of Nil
      FACEPLATE_HIDDEN_ARG_DECLARED = [] of Nil
      FACEPLATE_FIELD_NAMES = [] of Nil
      FACEPLATE_VALIDATORS = [] of Nil
      FACEPLATE_ZEROARG_VALIDATORS = [] of Nil
      FACEPLATE_ZEROARG_ON_ERROR   = [] of Nil
      FACEPLATE_BUILTINS = {} of Nil => Nil
      FACEPLATE_BUILTINS_DISABLED = [] of Nil
      FACEPLATE_BUILTIN_FLAGS_EMITTED = [] of Nil
      FACEPLATE_BUILTIN_SUBS_EMITTED  = [] of Nil
      FACEPLATE_BUILTIN_FIELD_KINDS = {} of Nil => Nil

      FACEPLATE_MERGED_VALIDATORS     = [] of Nil
      FACEPLATE_MERGED_ACTION_NAMES   = [] of Nil
      FACEPLATE_MERGED_HOOKS_BEFORE   = [] of Nil
      FACEPLATE_MERGED_HOOKS_AFTER    = [] of Nil
      FACEPLATE_MERGED_HOOKS_ON_ERROR = [] of Nil

      macro finished
        __faceplate_check_zeroarg_shadowing
        __faceplate_precompute_merged
        __faceplate_finalize_call_shape
      end
    end

    macro disable_builtins
      {% FACEPLATE_BUILTINS_DISABLED << true %}
    end

    def self.schema : ::Faceplate::Schema
      @@_schema_cache ||= begin
        computed = {% begin %}
          {%
            chain = [] of ::Object
            ([@type] + @type.ancestors).each { |a| chain.unshift(a) if a.class? && a < ::Faceplate::Command }
            claimed = {} of ::String => ::String
            groups = {} of ::String => ::Object
            sch_examples = [] of ::Object
            group_origin = {} of ::String => ::Object
            chain.each do |a|
              {short: "-", long: "--"}.each do |kind, prefix|
                a.constant("FACEPLATE_CLAIMED_#{kind.id.stringify.upcase.id}S").each do |name, owner|
                  flag = prefix + name
                  if existing = claimed[flag]
                    raise "#{kind.id} flag `#{flag.id}` is declared on both `#{existing.id}` and `#{owner[:ident].id}`"
                  end
                  claimed[flag] = owner[:ident]
                end
              end
              a.constant("FACEPLATE_GROUPS").each do |k, v|
                raise "group `#{k.id}` is declared on both `#{group_origin[k]}` and `#{a}`" if group_origin[k]
                group_origin[k] = a
                groups[k] = v
              end
              a.constant("FACEPLATE_EXAMPLES").each { |entry| sch_examples << entry }
            end

            field_anns = @type.instance_vars.map { |iv| iv.annotation(::Faceplate::Field) }.select { |ann| ann }
            all_names = field_anns.map { |ann| ann[:name] }
            previous = nil
            field_anns.each do |ann|
              if ann[:kind] == :argument
                if previous
                  raise "argument `#{ann[:name].id}` declared AFTER variadic argument `#{previous[:name].id}`" if previous[:multi]
                  raise "REQUIRED argument `#{ann[:name].id}` follows optional argument `#{previous[:name].id}`" if ann[:required] && !previous[:required]
                  raise "VISIBLE argument `#{ann[:name].id}` follows hidden argument `#{previous[:name].id}`" if previous[:hidden] && !ann[:hidden]
                end
                previous = ann
              elsif ann[:requires]
                ann[:requires].each do |required|
                  raise "field `#{ann[:name].id}` requires unknown field `#{required}`. Declared fields: #{all_names}" unless all_names.includes?(required)
                end
              end
            end
          %}
          ::Faceplate::Schema.new(
            # Developer-authored prose and names go through verbatim — the `name` macro and the
            # literal checks in `macros/` already reject accidents at compile time, and anything
            # reaching here through a hand-written `self.faceplate_*` override is trusted code.
            command_name: faceplate_name,
            # `.presence` on every prose field is a rendering contract, not defanging: absent
            # prose must arrive as nil so each surface *skips* it. A blank string instead reaches
            # ~15 sinks that assume "present" — help rows ljust to trailing whitespace, man emits
            # `blank \-` in `.SH NAME` plus empty `.SH NOTES` and stray lines after `.TP`, docs
            # gets dangling `— ` items. It is blank-based (not just empty) to match whitespace-only
            # values, and it is applied here, at the single schema boundary, rather than at each sink.
            description: faceplate_description.presence,
            version: faceplate_version.presence,
            epilog: faceplate_epilog.presence,
            banner: faceplate_banner.presence,
            examples: [
              {% for e in sch_examples %}
                ::Faceplate::ExampleInfo.new({{ e[:command] }}, {{ e[:description] }}.presence),
              {% end %}
            ] of ::Faceplate::ExampleInfo,
            aliases: faceplate_aliases,
            fields: [
              {% for ann in field_anns %}
                ::Faceplate::FieldInfo.new(
                  {% for key, value in ann.named_args %}
                    {{ key.id }}: {{ value }}{% if key == "description" %}.presence{% end %},
                  {% end %}
                ),
              {% end %}
            ] of ::Faceplate::FieldInfo,
            groups: [
              {% for name, group in groups %}
                ::Faceplate::GroupInfo.new(
                  {{ name }},
                  {{ group[:require] }},
                  [{{ group[:members].splat }}] of ::String,
                ),
              {% end %}
            ] of ::Faceplate::GroupInfo,
            has_own_call: __faceplate_has_own_call?,
          )
        {% end %}
        computed
      end
    end

    def self.faceplate_name : String
      ::Faceplate::Names.canonical(name)
    end

    {% for property in %w[description version epilog banner] %}
      def self.faceplate_{{ property.id }} : String?
        nil
      end
    {% end %}

    def self.faceplate_aliases : Array(String)
      [] of String
    end

    def call : Int32?
      nil
    end
  end
end
