module Faceplate
  # Contract for user types populated from argv/env: define `self.parse(raw : String) : self`.
  module Parsable
    macro included
      extend ::Faceplate::Parsable::ClassMethods
    end

    module ClassMethods
      abstract def parse(raw : String)
    end
  end
end
