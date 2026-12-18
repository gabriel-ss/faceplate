require "./environment"
require "./parser/lexer"

module Faceplate
  class CompletionContext
    getter schema : Schema
    @lexed : Parser::Lexer::Result?

    def initialize(lexed : Parser::Lexer::Result, @argv : Array(String), @env : Environment)
      @schema = lexed.leaf.schema
      @lexed = lexed
    end

    def self.empty(schema : Schema) : self
      new(schema)
    end

    private def initialize(@schema : Schema)
      @argv = [] of String
      @env = {} of String => String
    end

    def argv : Array(String)
      @argv.dup
    end

    def env : Hash(String, String)
      Faceplate.copy_environment(@env)
    end

    def command_path : Array(String)
      @lexed.try(&.path_names.dup) || [schema.command_name]
    end

    def positionals : Array(String)
      return [] of String unless lexed = @lexed
      lexed.tokens.compact_map { |token| token.raw if token.kind.positional? }
    end

    def option(name : String | Symbol) : String?
      option_values[name.to_s]?.try(&.last?)
    end

    def options(name : String | Symbol) : Array(String)
      option_values[name.to_s]?.try(&.dup) || [] of String
    end

    def provided?(name : String | Symbol) : Bool
      key = name.to_s
      return true if option_values.has_key?(key)
      return false unless lexed = @lexed
      index = schema.arguments.index { |field| field.name == key }
      !index.nil? && index < lexed.positionals_seen
    end

    private getter(option_values : Hash(String, Array(String))) do
      values = {} of String => Array(String)
      if lexed = @lexed
        each_binding(lexed) do |binding, value|
          if binding.owner != lexed.leaf
            local = Parser::Token::Binding.resolve(lexed.leaf, binding.name)
            next unless local && binding.compatible?(local)
            binding = local
          end
          next unless field = binding.field
          entries = values[field.name] ||= [] of String
          entries << value if value
        end
      end
      values
    end

    private def each_binding(lexed : Parser::Lexer::Result, &) : Nil
      lexed.tokens.each do |token|
        next unless binding = token.binding
        next if token.malformed_cluster?
        value = token.inline_value
        if !value && binding.takes_value? && (following = lexed.tokens[token.argv_index + 1]?) && following.kind.value?
          value = following.raw
        end
        if token.kind.short?
          token.short_chain.each_with_index do |part, index|
            yield part, index == token.short_chain.size - 1 ? value : nil
          end
        else
          yield binding, value
        end
      end
    end
  end
end
