require "colorize"
require "./environment"

module Faceplate
  # ANSI styling policy shared by every output surface.
  module Style
    extend self

    def color?(io : IO, env : Environment? = ENV) : Bool
      override = (env || ENV)["NO_COLOR"]?
      return false if override && !override.empty?
      io.is_a?(IO::FileDescriptor) && io.tty?
    end

    def configure_for(stdout : IO, env : Environment? = ENV) : Nil
      ::Colorize.enabled = color?(stdout, env)
    end

    def render(text : String, *, on io : IO, codes : Array(String), env : Environment? = ENV) : String
      return text unless color?(io, env)
      "\e[#{codes.join(';')}m#{text}\e[0m"
    end

    def strip_ansi(text : String) : String
      text.gsub(::Faceplate::Text::ANSI_SEQUENCE, "")
    end
  end
end
