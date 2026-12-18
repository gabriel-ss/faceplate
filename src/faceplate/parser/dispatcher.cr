require "../suggest"
require "../errors"
require "./lexer"

module Faceplate::Parser
  record DispatchResult,
    path : Array(Command.class),
    path_names : Array(String),
    rest : Array(String),
    tokens : Array(Token) = [] of Token do
    def leaf : Command.class
      path.last
    end

    def each_option(token : Token, &) : Nil
      if token.kind.long?
        unless binding = token.binding
          name = token.name || raise InternalError.new("long option token has no name")
          unknown_option(name)
        end
        yield scoped(binding), token.inline_value
      elsif token.kind.short?
        token.short_chain.each_with_index do |binding, index|
          value = token.inline_value if index == token.short_chain.size - 1
          yield scoped(binding), value
        end
        if ch = token.unknown_short
          unknown_option(ch)
        end
      end
    end

    private def scoped(binding : Token::Binding) : Token::Binding
      return binding if binding.owner == leaf
      local = Token::Binding.resolve(leaf, binding.name)
      return local if local && binding.compatible?(local)
      out_of_scope(binding.flag, binding.owner)
    end

    private def out_of_scope(flag : String, owner : Command.class) : NoReturn
      parent = path_names[path.index!(owner)]
      raise ParseError.new("unknown option #{flag.inspect} for #{path_names.last.inspect}: it's an option of #{parent.inspect}. Options are scoped to the command they follow.")
    end

    private def unknown_option(name : Char | String) : NoReturn
      case name
      when ""  then raise ParseError.new(%(missing option name before `=` in "--="))
      when '=' then raise ParseError.new("unexpected `=` in short option `-=`")
      when '-' then raise ParseError.new("unexpected `-` in short compound")
      end
      flag = name.is_a?(Char) ? "-#{name}" : "--#{name}"
      path.reverse_each do |klass|
        next unless Token::Binding.resolve(klass, name)
        out_of_scope(flag, klass) unless klass == leaf
        sub = path_names.last.inspect
        raise ParseError.new("unknown option #{flag.inspect}: it's an option of the #{sub} subcommand; place it after #{sub}.")
      end
      if name.is_a?(Char)
        raise ParseError.new("unknown short option #{flag.inspect}")
      end
      suggestion = Faceplate.suggest(name, leaf.schema.all_visible_long_names)
      message = "unknown option #{flag.inspect}"
      message += " (did you mean #{"--#{suggestion}".inspect}?)" if suggestion
      raise ParseError.new(message, suggestion: suggestion)
    end
  end

  class Dispatcher
    getter! result : DispatchResult

    def initialize(@root : Command.class, @argv : Array(String), @program_name : String? = nil)
    end

    def resolve : DispatchResult
      lexed = Lexer.lex(@root, @argv, @program_name)
      stuck = lexed.stuck
      tokens = stuck ? lexed.tokens[0, stuck.argv_index] : lexed.tokens
      rest = tokens.compact_map { |token| token.raw unless token.kind.verb? }
      result = @result = DispatchResult.new(lexed.path, lexed.path_names, rest, tokens)
      if stuck
        tokens.each do |token|
          result.each_option(token) { |binding, value| binding.check_inline_value(value) }
        end
        raise ParseError.unknown_command(stuck.raw, lexed.leaf.schema)
      end
      result
    end
  end
end
