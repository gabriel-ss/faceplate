module Faceplate
  enum Source
    Default
    Env
    Argv
  end

  module Sources
    alias Source = ::Faceplate::Source
  end
end
