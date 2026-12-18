require "../command"

module Faceplate
  abstract class Command
    macro subcommand(__fp_klass, **opts)
      {%
        allowed_opts = %w[as aliases group]
        opts.keys.each do |key|
          raise "unknown kwarg `#{key}:` on `subcommand #{__fp_klass}` (valid: #{allowed_opts.join(", ").id})" unless allowed_opts.includes?(key.stringify)
        end

        if active_section = FACEPLATE_SECTION_STACK.last
          raise "`subcommand #{__fp_klass}` is declared inside `option_section #{active_section}` — `option_section` groups options, not subcommands. Declare the subcommand outside it; to group commands use `subcommand #{__fp_klass}, group: \"name\"`."
        end
        if active_group = FACEPLATE_GROUP_STACK.last
          raise "`subcommand #{__fp_klass}` is declared inside group `#{active_group[:name].id}` — a `group` constrains value-bearing options, not subcommands. Declare the subcommand outside it; to group commands use `subcommand #{__fp_klass}, group: \"name\"`."
        end

        explicit_name = opts[:as]
        explicit_aliases = opts[:aliases]
        group = opts[:group]
        raise "subcommand `aliases:` must be an Array literal of String literals (got `#{explicit_aliases}` :: #{explicit_aliases.class_name}) on `subcommand #{__fp_klass}`" unless explicit_aliases.nil? || explicit_aliases.is_a?(ArrayLiteral)
        explicit_aliases ||= [] of ::String
        raise "subcommand `as:` must be a String literal (got `#{explicit_name}` :: #{explicit_name.class_name}) on `subcommand #{__fp_klass}` — constants/expressions aren't supported because collision checks operate on the literal value" unless explicit_name.nil? || explicit_name.is_a?(StringLiteral)
        explicit_aliases.each do |a|
          raise "subcommand `aliases:` entries must be String literals (got `#{a}` :: #{a.class_name}) on `subcommand #{__fp_klass}` — constants/expressions aren't supported" unless a.is_a?(StringLiteral)
        end
        unless group.nil?
          raise "subcommand `group:` must be a String literal (got `#{group}` :: #{group.class_name}) on `subcommand #{__fp_klass}`" unless group.is_a?(StringLiteral)
          raise "subcommand `group:` on `subcommand #{__fp_klass}` is empty — pass a non-empty group label or drop the kwarg to use the default ungrouped placement" if group.empty?
          raise "subcommand `group:` on `subcommand #{__fp_klass}` contains control characters (#{group}) — these break help section headings" if group =~ ::Faceplate::CONTROL_CHARS_PATTERN
        end

        raise "subcommand argument must be a command class (got `#{__fp_klass}` :: #{__fp_klass.class_name}) — pass the class itself, e.g. `subcommand MyCommand, as: \"name\"`" unless __fp_klass.is_a?(Path) || __fp_klass.is_a?(TypeNode)

        child_snapshot = __fp_klass.resolve?
        canonical = explicit_name
        in_class_aliases = nil
        if child_snapshot && child_snapshot.class? && child_snapshot <= ::Faceplate::Command
          ([child_snapshot] + child_snapshot.ancestors).each do |a|
            if a < ::Faceplate::Command
              canonical ||= a.constant("FACEPLATE_NAME_OVERRIDE")
              in_class_aliases ||= a.constant("FACEPLATE_ALIASES_OVERRIDE")
            end
          end
        end
        canonical ||= __fp_klass.id.stringify.split("::").last.underscore.tr("_", "-")
        raise "alias `#{canonical.id}` on `subcommand #{__fp_klass}` matches the canonical name `#{canonical.id}` — drop the alias, or rename the canonical (via the child's `name` declaration or registration-site `as:`)" if explicit_aliases.includes?(canonical)
        all_aliases = (explicit_aliases + (in_class_aliases || [] of ::String)).uniq - [canonical]

        raise "subcommand registration name on `#{__fp_klass}` is empty — pass a non-empty `as:` or drop the kwarg to use the class-derived name" if canonical.empty?
        raise "subcommand registration name `#{canonical.id}` on `#{__fp_klass}` must match [A-Za-z0-9._][A-Za-z0-9._-]*" unless canonical =~ ::Faceplate::SAFE_NAME
        raise "subcommand registration name `#{canonical.id}` on `#{__fp_klass}` is reserved by the framework (the completion-protocol verb) — pick a different name" if canonical == "__faceplate_complete"
        all_aliases.each do |a|
          raise "subcommand alias `__faceplate_complete` on `#{__fp_klass}` is reserved by the framework — pick a different alias" if a == "__faceplate_complete"
          raise "subcommand alias on `#{__fp_klass}` is empty" if a.empty?
          raise "subcommand alias `#{a.id}` on `#{__fp_klass}` must match [A-Za-z0-9._][A-Za-z0-9._-]*" unless a =~ ::Faceplate::SAFE_NAME
        end

        # Named like hook methods (type tag + index) so it can't collide with a
        # sibling's resolver or shadow an ancestor's, whatever the subcommand name.
        tag = @type.name.gsub(/_/, "_u").gsub(/::/, "_c")
        resolver = "__faceplate_resolve_subcommand_#{tag}_#{FACEPLATE_PENDING_SUBCOMMANDS.size}"

        FACEPLATE_PENDING_SUBCOMMANDS << {
          __fp_klass:       __fp_klass,
          klass_snapshot:   child_snapshot,
          canonical:        canonical,
          aliases:          all_aliases,
          resolver:         resolver,
          explicit_name:    explicit_name,
          explicit_aliases: explicit_aliases,
          group:            group,
        }
      %}
    end

    private macro __faceplate_finalize_subcommands
      {%
        unless FACEPLATE_PENDING_SUBCOMMANDS.empty?
          existing_subs = ([@type] + @type.ancestors).reduce([] of ::Object) do |subs, a|
            a < ::Faceplate::Command ? a.constant("FACEPLATE_SUBCOMMANDS") + subs : subs
          end
        end
      %}
      {% for pending in FACEPLATE_PENDING_SUBCOMMANDS %}
        {%
          __fp_klass = pending[:__fp_klass]
          canonical = pending[:canonical]
          all_aliases = pending[:aliases]
          resolver = pending[:resolver]

          klass_resolved = __fp_klass.resolve

          raise "subcommand `#{__fp_klass}` on `#{@type}` must inherit from `Faceplate::Command` (got `#{klass_resolved}` :: #{klass_resolved.class_name})" unless klass_resolved.class? && klass_resolved <= ::Faceplate::Command

          raise "subcommand `#{__fp_klass}` on `#{@type}` is abstract — abstract classes can't be instantiated as commands. Register one of its concrete subclasses instead, or remove the `abstract` modifier." if klass_resolved.abstract?

          raise "subcommand `#{__fp_klass}` on `#{@type}` creates a cycle (a command registering itself). Pick a different class." if klass_resolved == @type
          raise "subcommand `#{__fp_klass}` is an ancestor of `#{@type}` — registering it creates a cycle in the command tree. Pick a different class." if @type.ancestors.includes?(klass_resolved)
          raise "subcommand `#{__fp_klass}` is a descendant of `#{@type}` — registering it creates a self-recursion cycle (the child class would inherit the registration pointing back to itself). Pick a non-descendant class." if klass_resolved.ancestors.includes?(@type)

          # Worklist walk of everything reachable from the child: macro `each` also visits the
          # entries appended to `cycle_seen` while it iterates.
          cycle_seen = [klass_resolved] of ::Object
          cycle_seen.each do |current|
            raise "subcommand `#{__fp_klass}` on `#{@type}` creates an indirect cycle in the command tree (`#{__fp_klass}` transitively registers `#{@type}` as a descendant). Pick a different class or remove the back-reference." if current == @type
            if current < ::Faceplate::Command
              ([current] + current.ancestors).select { |a| a < ::Faceplate::Command }.each do |a|
                (a.constant("FACEPLATE_SUBCOMMANDS") + a.constant("FACEPLATE_PENDING_SUBCOMMANDS")).each do |entry|
                  child = entry[:klass_resolved] || entry[:klass_snapshot]
                  cycle_seen << child if child && !cycle_seen.includes?(child)
                end
              end
            end
          end

          existing_subs.each do |existing|
            raise "subcommand name `#{canonical.id}` is already registered for `#{existing[:class_name].id}`" if existing[:canonical] == canonical
            raise "subcommand name `#{canonical.id}` conflicts with an alias on `#{existing[:class_name].id}`" if existing[:aliases].includes?(canonical)
            all_aliases.each do |alias_name|
              raise "subcommand alias `#{alias_name.id}` conflicts with the canonical name of `#{existing[:class_name].id}`" if existing[:canonical] == alias_name
              raise "subcommand alias `#{alias_name.id}` conflicts with an alias on `#{existing[:class_name].id}`" if existing[:aliases].includes?(alias_name)
            end
          end

          registration = {
            __fp_klass:       __fp_klass,
            klass_resolved:   klass_resolved,
            class_name:       __fp_klass.id.stringify,
            canonical:        canonical,
            aliases:          all_aliases,
            explicit_name:    pending[:explicit_name],
            explicit_aliases: pending[:explicit_aliases],
            resolver:         resolver,
            group:            pending[:group],
            builtin:          ::Faceplate::Command::BUILTIN_KINDS.keys.find { |kind| ::Faceplate::Command::BUILTIN_KINDS[kind][:command] == "::#{klass_resolved}" },
          }
          FACEPLATE_SUBCOMMANDS << registration
          existing_subs << registration
        %}

        def self.{{ resolver.id }} : ::Faceplate::Command.class
          {{ __fp_klass }}
        end
      {% end %}
    end
  end
end
