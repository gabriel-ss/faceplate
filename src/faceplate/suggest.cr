require "levenshtein"
require "./errors"

module Faceplate
  # Returns the closest plausible typo match. Tiny inputs use a tighter limit.
  def self.suggest(needle : String, candidates : Enumerable(String)) : String?
    size = needle.size
    tolerance = case size
                when 0, 1 then 0
                when 2    then 1
                else           (size // 3).clamp(2, 4)
                end
    found = ::Levenshtein.find(needle, candidates, tolerance)
    found == needle ? nil : found
  end

  class ParseError
    protected def self.unknown_command(name : String, schema : Schema, noun = "command") : self
      candidates = schema.subcommands.flat_map { |sub| sub.aliases.unshift(sub.canonical) }
      suggestion = Faceplate.suggest(name, candidates)
      message = "unknown #{noun} #{name.inspect}"
      message += " (did you mean #{suggestion.inspect}?)" if suggestion
      new(message, suggestion: suggestion)
    end
  end
end
