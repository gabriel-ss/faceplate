module Faceplate
  # Control-character vocabulary shared by the surfaces that handle *untrusted* text.
  #
  # Developer-authored prose (descriptions, epilogs, banners, versions) is trusted and
  # emitted verbatim; only compile-time literal checks guard it. What lives here serves
  # the two things that are not trusted or not free-form:
  #
  # * `CONTROL_CHARS` / `CONTROL_RUN_RE` + `flatten_controls` — end-user data (argv echoes
  #   in errors, completion candidates) and single-line format contracts (roff `.TH`
  #   fields, Markdown table cells).
  # * `scrub_command_name` — externally supplied names (`PROGRAM_NAME`, `argv[0]`, an
  #   explicit `program_name:`) that get echoed into usage lines.
  #
  # Nothing here filters developer prose, and that holds end-to-end: prose carrying control
  # bytes lands raw in generated man / docs files too (`roff_prose` splits only on `\n`,
  # `md_text` normalizes only `\r`). Deliberate — flattening at the generator would
  # re-introduce prose filtering by the back door. Only single-line *format contracts*
  # inside those generators (roff `.TH` fields, Markdown table cells) still collapse runs.
  #
  # `ANSI_SEQUENCE` is the shared escape grammar behind `Style.strip_ansi`. It must keep
  # swallowing OSC/DCS/SOS/PM/APC *payloads* whole, not just the introducer: a developer
  # banner may legitimately carry those, and piped output would otherwise leak the payload
  # text as visible garbage.
  module Text
    extend self

    CONTROL_CHARS  = "\\x00-\\x1f\\x7f\\x{85}\\x{90}\\x{98}\\x{9b}\\x{9c}\\x{9d}\\x{9e}\\x{9f}"
    CONTROL_RUN_RE = ::Regex.new("[#{CONTROL_CHARS}]+")

    ANSI_SEQUENCE = /\e\[[0-?]*[ -\/]*[@-~]|\e\][^\a\e]*(?:\a|\e\\)?|\e[P^X_][^\e]*(?:\e\\)?|\e[ -~]?/

    def scrub_command_name(text : String) : String
      text.gsub(CONTROL_RUN_RE, "")
    end

    def flatten_controls(text : String) : String
      text.gsub(CONTROL_RUN_RE, " ")
    end
  end
end
