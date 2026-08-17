module Faceplate
  # Names embedded in generated shell, roff, usage, and Markdown output.
  SAFE_NAME = /\A[A-Za-z0-9._][A-Za-z0-9._-]*\z/

  # Kept as a literal so macro guards can reject control characters.
  CONTROL_CHARS_PATTERN = /[\x00-\x1f\x7f\x{80}-\x{9f}]/

  module Names
    extend self

    def canonical(class_name : String) : String
      kebab(class_name.rpartition("::").last.underscore)
    end

    def kebab(name : String) : String
      name.tr("_", "-")
    end
  end
end
