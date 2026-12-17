require "colorize"

module Faceplate
  # ANSI styling policy shared by every output surface.
  module Style
    extend self

    def color?(io : IO, env : Hash(String, String)? = nil) : Bool
      override = env ? env["NO_COLOR"]? : ENV["NO_COLOR"]?
      return false if override && !override.empty?
      io.is_a?(IO::FileDescriptor) && io.tty?
    end

    def configure_for(stdout : IO, env : Hash(String, String)? = nil) : Nil
      ::Colorize.enabled = color?(stdout, env)
    end

    def render(text : String, *, on io : IO, codes : Array(String), env : Hash(String, String)? = nil) : String
      return text unless color?(io, env)
      "\e[#{codes.join(';')}m#{text}\e[0m"
    end

    def strip_ansi(text : String) : String
      text.gsub(::Faceplate::Text::ANSI_SEQUENCE, "")
    end
  end
end
