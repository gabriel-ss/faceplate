require "./parser/dispatcher"
require "./parser/matcher"
require "./sources/env"

module Faceplate
  module Runtime
    extend self

    def populate(instance : Command, dispatch : Parser::DispatchResult, env : Hash(String, String), *, for_execution = false) : Array(ActionInfo)
      matcher = Parser::Matcher.new(instance, dispatch)
      begin
        matcher.match
      rescue err
        Sources.apply_env(instance, env, recovering: true) if for_execution && !err.is_a?(Sentinel)
        raise err
      end
      Sources.apply_env(instance, env)
      instance.__faceplate_mark_populated
      matcher.pending_actions
    end

    def validate(instance : Command) : Nil
      instance.check_required
      instance.check_groups
      instance.check_flag_constraints
      instance.__faceplate_run_validators
    end
  end

  abstract class Command
    def self.parse(argv : Array(String) = ARGV, env : Hash(String, String) = ENV.to_h)
      dispatch = ::Faceplate::Parser::Dispatcher.new(self, argv).resolve
      instance = {% if ([@type] + @type.ancestors).any? { |ancestor| ancestor < ::Faceplate::Command && !ancestor.constant("FACEPLATE_SUBCOMMANDS").empty? } %}
                   dispatch.leaf.new
                 {% else %}
                   new
                 {% end %}
      ::Faceplate::Runtime.populate(instance, dispatch, env)
      if dispatch.leaf.schema.has_subcommands? && !dispatch.leaf.schema.has_own_call?
        raise ::Faceplate::ParseError.new("missing subcommand for #{dispatch.path_names.last.inspect}")
      end
      ::Faceplate::Runtime.validate(instance)
      instance
    end
  end
end
