require "./source"
require "../command"

module Faceplate::Sources
  def self.apply_env(instance : Command, env : Hash(String, String), *, recovering = false) : Nil
    first_error = nil
    instance.class.schema.each_field do |field|
      next unless variable = field.env
      next unless raw = env[variable]?
      next if instance.__faceplate_source_of(field.name).argv?
      label = "env `#{variable}`"
      begin
        if delimiter = field.env_split
          next if raw.empty?
          raw.split(delimiter) { |part| instance.__faceplate_set(field.name, part, Source::Env, label) }
        else
          instance.__faceplate_set(field.name, raw, Source::Env, label)
        end
      rescue err : InternalError | Sentinel
        raise err unless recovering
      rescue err : ParseError
        first_error ||= err
      rescue err
        first_error ||= ParseError.new("#{label}: #{Text.flatten_controls(err.message.presence || err.class.name)}")
      end
    end
    raise first_error if first_error && !recovering
  end
end
