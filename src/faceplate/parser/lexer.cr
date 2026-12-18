require "../command"
require "./token"

module Faceplate::Parser
  module Lexer
    extend self

    record Result,
      tokens : Array(Token),
      path : Array(Command.class),
      path_names : Array(String),
      pending_value : Token::Binding? = nil,
      stuck : Token? = nil,
      positionals_seen : Int32 = 0,
      end_of_opts : Bool = false do
      def leaf : Command.class
        path.last
      end
    end

    def lex(root : Command.class, argv : Array(String), program_name : String? = nil) : Result
      tokens = Array(Token).new(argv.size)
      path = [root] of Command.class
      path_names = [program_name || root.faceplate_name]
      current = root
      positionals_seen = 0
      end_of_opts = false
      pending_value : Token::Binding? = nil
      stuck : Token? = nil

      argv.each_with_index do |raw, i|
        if end_of_opts
          tokens << Token.new(:positional, i, raw)
          positionals_seen += 1
        elsif pending_value
          tokens << Token.new(:value, i, raw)
          pending_value = nil
        elsif raw == "--"
          tokens << Token.new(:terminator, i, raw)
          end_of_opts = true
        elsif option_like?(raw, current)
          token = raw.starts_with?("--") ? classify_long(raw, i, current) : classify_short(raw, i, current)
          tokens << token
          pending_value = pending_binding(token, argv[i + 1]?, stuck)
        elsif !stuck && (info = current.schema.find_subcommand(raw))
          current = info.klass
          path << current
          path_names << info.canonical
          tokens << Token.new(:verb, i, raw, name: info.canonical, verb_klass: current)
        else
          token = Token.new(:positional, i, raw)
          schema = current.schema
          stuck ||= token if schema.has_subcommands?
          end_of_opts = schema.passthrough_index == positionals_seen
          positionals_seen += 1
          tokens << token
        end
      end

      Result.new(tokens, path, path_names, pending_value, stuck, positionals_seen, end_of_opts)
    end

    private def pending_binding(token : Token, following : String?, stuck : Token?) : Token::Binding?
      return if token.inline_value
      return unless binding = token.binding
      return unless binding.takes_value?
      return if !stuck && following && binding.owner.schema.find_subcommand(following)
      binding
    end

    private def classify_long(raw : String, index : Int32, klass : Command.class) : Token
      name, separator, value = raw[2..].partition('=')
      Token.new(:long, index, raw, name: name, binding: Token::Binding.resolve(klass, name),
        inline_value: separator.empty? ? nil : value)
    end

    def classify_short(raw : String, index : Int32, klass : Command.class) : Token
      body = raw[1..]
      chain = Array(Token::Binding).new(1)
      inline_value = unknown_short = nil
      body.each_char_with_index do |char, i|
        unless binding = Token::Binding.resolve(klass, char)
          if char == '=' && !chain.empty?
            inline_value = body[(i + 1)..]
          elsif chain.last?.try(&.field.try(&.accumulate?)) && !char.ascii_letter? && !(char == '-' && i == body.size - 1)
            inline_value = body[i..]
          else
            unknown_short = char
          end
          break
        end
        chain << binding
        if binding.takes_value?
          inline_value = body[(i + 1)..].lchop('=') if i + 1 < body.size
          break
        end
      end
      Token.new(:short, index, raw, name: body, binding: chain.last?, short_chain: chain,
        inline_value: inline_value, unknown_short: unknown_short)
    end

    def option_like?(token : String, klass : Command.class) : Bool
      return false unless token.starts_with?('-') && token.size > 1
      ch = token[1]
      (ch.ascii_number? || ch == '.') ? klass.schema.owns_short?(ch) : true
    end
  end
end
