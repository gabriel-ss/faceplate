module Faceplate
  alias Environment = ::ENV.class | Hash(String, String)

  protected def self.copy_environment(env : Environment) : Hash(String, String)
    env.is_a?(Hash) ? env.dup : env.to_h
  end
end
