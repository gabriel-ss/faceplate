require "../spec_helper"
require "file_utils"

private DEMO_BIN = begin
  bin = "/tmp/faceplate-exhaustive-spec-#{::Process.pid}"
  status = Process.run(
    "crystal", ["build", "--no-debug", "spec/integration/exhaustive.cr", "-o", bin],
    output: Process::Redirect::Inherit,
    error: Process::Redirect::Inherit,
  )
  raise "failed to build exhaustive-fixture binary" unless status.success?
  bin
end

private def shell_available?(shell : String) : Bool
  Process.run("which", [shell], output: Process::Redirect::Close, error: Process::Redirect::Close).success?
end

private def utf8_locale : String?
  io = IO::Memory.new
  return unless Process.run("locale", ["-a"], output: io, error: Process::Redirect::Close).success?
  available = io.to_s.lines.map(&.strip)
  %w[C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8].find { |loc| available.includes?(loc) }
end

private def with_sandbox(& : String ->)
  dir = File.tempname("faceplate-completion-spec-", "")
  Dir.mkdir_p(dir)
  begin
    yield dir
  ensure
    FileUtils.rm_rf(dir)
  end
end

private def gen_completion(shell : String, sandbox : String) : String
  case shell
  when "bash" then "#{sandbox}/.demo-completion"
  when "zsh"  then "#{sandbox}/.zfunc/_demo"
  when "fish" then "#{sandbox}/demo.fish"
  else             raise "unknown shell #{shell}"
  end
end

private def write_completion(shell : String, sandbox : String)
  path = gen_completion(shell, sandbox)
  Dir.mkdir_p(File.dirname(path))
  demo_link = "#{sandbox}/demo"
  File.symlink(DEMO_BIN, demo_link) unless File.exists?(demo_link)
  File.write(path, capture_stdout([demo_link, "--generate-completion", shell]))
end

private def capture_stdout(cmd : Array(String), env : Hash(String, String)? = nil) : String
  io = IO::Memory.new
  status = Process.run(cmd[0], cmd[1..], env: env, output: io, error: Process::Redirect::Inherit)
  raise "failed: #{cmd.join(' ')}" unless status.success?
  io.to_s
end

private def run_shell(shell : String, sandbox : String, script : String, extra_env : Hash(String, String)? = nil) : String
  env = {"HOME" => sandbox, "PATH" => ENV["PATH"]}
  extra_env.try { |e| env.merge!(e) }
  case shell
  when "bash"
    capture_stdout(["bash", "--noprofile", "--norc", "-c", script], env: env)
  when "zsh"
    capture_stdout(["zsh", "-f", "-c", script], env: env)
  when "fish"
    capture_stdout(["fish", "-c", script], env: env)
  else
    raise "unknown shell #{shell}"
  end
end

describe "shell completions (real-shell battle test)" do
  describe "bash" do
    bash = shell_available?("bash")
    pending "bash not in PATH" unless bash

    if bash
      it "produces the expected COMPREPLY for every level of the tree" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}

            run_completion() {
              local input="$1"
              local words=()
              read -ra words <<< "$input"
              COMP_WORDS=("${words[@]}")
              COMP_CWORD=$((${#words[@]} - 1))
              if [[ "$input" == *" " ]]; then
                COMP_WORDS+=("")
                COMP_CWORD=$((${#words[@]}))
              fi
              COMP_LINE="$input"
              COMP_POINT=${#input}
              COMPREPLY=()
              _faceplate_demo "#{DEMO_BIN}"
              echo "$input -> [${COMPREPLY[*]}]"
            }

            run_completion "demo "
            run_completion "demo r"
            run_completion "demo run --d"
            run_completion "demo db "
            run_completion "demo db migrate --s"
            run_completion "demo run --preset "
            SH

          out.should match(/demo  -> \[.*\brun\b.*\bvalidate\b.*\bdb\b.*\becho\b.*\]/)
          out.should match(/demo r -> \[.*\brun\b.*\br\b.*\]/)
          out.should contain "demo run --d -> [--dry-run]"
          out.should match(/demo db  -> \[.*\bmigrate\b.*\bstat\b.*\]/)
          out.should contain "demo db migrate --s -> [--steps]"
          out.should match(/demo run --preset  -> \[.*\bdebug\b.*\brelease\b.*\]/)
        end
      end

      it "reassembles a word that bash split on '=' (attached option value)" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            COMP_LINE="demo run --preset=de"
            COMP_POINT=${#COMP_LINE}
            COMP_WORDS=(demo run --preset = de)
            COMP_CWORD=4
            COMPREPLY=()
            _faceplate_demo "#{DEMO_BIN}"
            echo "attached -> [${COMPREPLY[*]}]"
            SH

          out.should contain "attached -> [debug]"
        end
      end

      it "omits a blank COMPREPLY entry when a candidate equals the typed word" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            COMP_LINE="demo run --headers Accept="
            COMP_POINT=${#COMP_LINE}
            COMP_WORDS=(demo run --headers Accept =)
            COMP_CWORD=4
            COMPREPLY=()
            _faceplate_demo "#{DEMO_BIN}"
            echo "count=${#COMPREPLY[@]}"
            SH

          out.should contain "count=0"
        end
      end

      it "completes when the cursor is mid-word" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            COMP_LINE="demo run"
            COMP_POINT=7
            COMP_WORDS=(demo run)
            COMP_CWORD=1
            COMPREPLY=()
            _faceplate_demo "#{DEMO_BIN}"
            echo "midword -> [${COMPREPLY[*]}]"
            SH

          out.should match(/midword -> \[.*\brun\b.*\]/)
        end
      end

      it "classifies the current word by byte offset past a multibyte char" do
        loc = utf8_locale
        pending! "no UTF-8 locale installed" unless loc
        if loc
          with_sandbox do |sandbox|
            write_completion("bash", sandbox)
            out = run_shell("bash", sandbox, <<-SH, {"LC_ALL" => loc})
              source #{gen_completion("bash", sandbox)}
              PRE='demo run --label Zoë --preset=deb'
              COMP_LINE='demo run --label Zoë --preset=deb tail'
              COMP_POINT=$(printf '%s' "$PRE" | wc -c)
              COMP_WORDS=(demo run --label Zoë --preset = deb tail)
              COMP_CWORD=6
              COMPREPLY=()
              _faceplate_demo "#{DEMO_BIN}"
              echo "mb -> [${COMPREPLY[*]}]"
              SH

            out.should contain "mb -> [debug]"
          end
        end
      end

      it "inserts a non-ASCII candidate literally, not ANSI-C-quoted, under a UTF-8 locale" do
        loc = utf8_locale
        pending! "no UTF-8 locale installed" unless loc
        if loc
          with_sandbox do |sandbox|
            write_completion("bash", sandbox)
            out = run_shell("bash", sandbox, <<-SH, {"LC_ALL" => loc})
              source #{gen_completion("bash", sandbox)}
              COMP_LINE='demo run --preset café'
              COMP_POINT=$(printf '%s' "$COMP_LINE" | wc -c)
              COMP_WORDS=(demo run --preset café)
              COMP_CWORD=3
              COMPREPLY=()
              _faceplate_demo "#{DEMO_BIN}"
              printf '%s\\n' "${COMPREPLY[@]}"
              SH

            out.should contain "café-release"
            out.should_not contain "303"
          end
        end
      end

      it "tokenizes quoted and escaped arguments before a later completion" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            t() {
              COMP_LINE="$1"
              COMP_POINT=${#COMP_LINE}
              COMPREPLY=()
              _faceplate_demo "#{DEMO_BIN}"
              echo "$2 -> [${COMPREPLY[*]}]"
            }
            t 'demo run --label "a b" --preset re' dquote
            t "demo run --label 'a b' --preset mi" squote
            t 'demo run --label a\\ b --preset fu' escape
            SH

          out.should contain "dquote -> [release]"
          out.should contain "squote -> [minimal-debug]"
          out.should contain "escape -> [full-release]"
        end
      end

      it "completes a value fragment inside an unclosed quote at the cursor" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            t() {
              COMP_LINE="$1"
              COMP_POINT=${#COMP_LINE}
              COMPREPLY=()
              _faceplate_demo "#{DEMO_BIN}"
              echo "$2 -> [${COMPREPLY[*]}]"
            }
            t 'demo run --preset "de' openval
            t 'demo run "task-' openpos
            SH

          out.should contain "openval -> [debug]"
          out.should match(/openpos -> \[.*\btask-deploy\b.*\btask-rollback\b.*\]/)
        end
      end

      it "does not regress the unquoted completion path" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            t() {
              COMP_LINE="$1"
              COMP_POINT=${#COMP_LINE}
              COMPREPLY=()
              _faceplate_demo "#{DEMO_BIN}"
              echo "$2 -> [${COMPREPLY[*]}]"
            }
            t 'demo r' subcmd
            t 'demo run --d' optname
            t 'demo run --preset=de' attached
            SH

          out.should match(/subcmd -> \[.*\brun\b.*\br\b.*\]/)
          out.should contain "optname -> [--dry-run]"
          out.should contain "attached -> [debug]"
        end
      end

      it "keeps the wordbreak strip aligned when an escape follows an unquoted `=`" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            t() {
              COMP_LINE="$1"
              COMP_POINT=${#COMP_LINE}
              COMPREPLY=()
              _faceplate_demo "#{DEMO_BIN}"
              echo "$2 -> [${COMPREPLY[*]}]"
            }
            t 'demo run --preset=fu\\l' escaped
            t 'demo run --preset=de' plain
            SH

          out.should contain "escaped -> [full-release]"
          out.should_not contain "--preset=full-release"
          out.should contain "plain -> [debug]"
        end
      end

      it "inserts the raw value when the cursor is inside an open quote" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          fake = "#{sandbox}/fakebin"
          File.write(fake, "#!/usr/bin/env bash\nprintf '%s\\n' 'my document'\n")
          File.chmod(fake, 0o755)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            COMP_LINE='demo --file "my doc'
            COMP_POINT=${#COMP_LINE}
            COMPREPLY=()
            _faceplate_demo "#{fake}"
            echo "openq -> [${COMPREPLY[0]}]"
            SH

          out.should contain "openq -> [my document]"
          out.should_not contain "my\\ document"
        end
      end

      it "escapes a metacharacter-bearing candidate with printf %q when unquoted" do
        with_sandbox do |sandbox|
          write_completion("bash", sandbox)
          fake = "#{sandbox}/fakebin"
          File.write(fake, "#!/usr/bin/env bash\nprintf '%s\\n' 'my document'\n")
          File.chmod(fake, 0o755)
          out = run_shell("bash", sandbox, <<-SH)
            source #{gen_completion("bash", sandbox)}
            COMP_LINE='demo --file my'
            COMP_POINT=${#COMP_LINE}
            COMPREPLY=()
            _faceplate_demo "#{fake}"
            echo "unquoted -> [${COMPREPLY[0]}]"
            SH

          out.should contain "unquoted -> [my\\ document]"
        end
      end
    end
  end

  describe "fish" do
    fish = shell_available?("fish")
    pending "fish not in PATH" unless fish

    if fish
      it "produces candidates for every level of the tree" do
        with_sandbox do |sandbox|
          File.symlink(DEMO_BIN, "#{sandbox}/demo")
          write_completion("fish", sandbox)
          script = <<-FISH
            set -gx PATH #{sandbox} $PATH
            source #{gen_completion("fish", sandbox)}
            for input in 'demo ' 'demo r' 'demo run --d' 'demo db ' 'demo db migrate --s' 'demo run --preset '
              echo "INPUT: $input"
              for c in (complete -C "$input")
                echo "  $c"
              end
            end
            FISH
          out = run_shell("fish", sandbox, script)

          out.should match(/INPUT: demo \n(.|\n)*?  run(\t[^\n]*)?\n/)
          out.should match(/INPUT: demo r\n(.|\n)*?  run(\t[^\n]*)?\n/)
          out.should match(/INPUT: demo run --d\n(.|\n)*?  --dry-run(\t[^\n]*)?\n/)
          out.should match(/INPUT: demo db \n(.|\n)*?  migrate(\t[^\n]*)?\n/)
          out.should match(/INPUT: demo db migrate --s\n(.|\n)*?  --steps(\t[^\n]*)?\n/)
          out.should match(/INPUT: demo run --preset \n(.|\n)*?  debug(\t[^\n]*)?\n/)
          out.should contain "Run a task"
        end
      end

      it "dequotes quoted tokens before passing them to the binary" do
        with_sandbox do |sandbox|
          File.symlink(DEMO_BIN, "#{sandbox}/demo")
          write_completion("fish", sandbox)
          script = <<-FISH
            set -gx PATH #{sandbox} $PATH
            source #{gen_completion("fish", sandbox)}
            echo "INPUT: quoted-sub"
            for c in (complete -C 'demo "db" ')
              echo "  $c"
            end
            echo "INPUT: quoted-prior"
            for c in (complete -C 'demo run --label "a b" --preset re')
              echo "  $c"
            end
            FISH
          out = run_shell("fish", sandbox, script)

          out.should match(/INPUT: quoted-sub\n(.|\n)*?  migrate(\t[^\n]*)?\n/)
          out.should match(/INPUT: quoted-prior\n(.|\n)*?  release(\t[^\n]*)?\n/)
        end
      end
    end
  end

  describe "zsh" do
    zsh = shell_available?("zsh")
    pending "zsh not in PATH" unless zsh

    if zsh
      it "loads as an autoloaded function without errors" do
        with_sandbox do |sandbox|
          write_completion("zsh", sandbox)
          out = run_shell("zsh", sandbox, <<-ZSH)
            fpath=("#{sandbox}/.zfunc" $fpath)
            autoload -Uz compinit
            compinit -u 2>/dev/null
            whence -v _demo
            ZSH
          out.should contain "_demo is an autoload"
        end
      end

      it "passes correctly-formatted name:description entries to _describe" do
        with_sandbox do |sandbox|
          write_completion("zsh", sandbox)
          out = run_shell("zsh", sandbox, <<-ZSH)
            _describe() {
              shift; shift
              local arr_name="$1"
              print -l -- "${(@P)arr_name}"
            }
            compdef() { :; }

            source #{gen_completion("zsh", sandbox)}

            echo "--- subcommands ---"
            words=(#{DEMO_BIN} "")
            CURRENT=2
            _demo

            echo "--- option names ---"
            words=(#{DEMO_BIN} "--")
            CURRENT=2
            _demo

            echo "--- option values (dynamic callback) ---"
            words=(#{DEMO_BIN} run --preset "")
            CURRENT=4
            _demo
            ZSH

          out.should contain "run:Run a task"
          out.should contain "validate:Validate"
          out.should contain "db:Database operations"
          out.should match(/^r:Run a task/m)
          out.should match(/^v:Validate/m)

          out.should contain "--help:Show this help"
          out.should contain "--version:Show version"
          out.should contain "--verbosity:Verbosity"

          out.should match(/^debug$/m)
          out.should match(/^release$/m)
          out.should match(/^full-release$/m)
          out.should_not match(/^debug:/m)
        end
      end

      it "dequotes quoted words before sending them to the binary" do
        with_sandbox do |sandbox|
          write_completion("zsh", sandbox)
          out = run_shell("zsh", sandbox, <<-ZSH)
            _describe() {
              shift; shift
              local arr_name="$1"
              print -l -- "${(@P)arr_name}"
            }
            compdef() { :; }

            source #{gen_completion("zsh", sandbox)}

            echo "--- quoted subcommand ---"
            words=(#{DEMO_BIN} '"db"' "")
            CURRENT=3
            _demo

            echo "--- quoted value partial ---"
            words=(#{DEMO_BIN} run --preset '"re"')
            CURRENT=4
            _demo
            ZSH

          out.should match(/quoted subcommand ---\n(.|\n)*?migrate:/)
          out.should match(/quoted value partial ---\n(.|\n)*?^release$/m)
        end
      end

      it "escapes a colon in a candidate name for the _describe separator" do
        with_sandbox do |sandbox|
          write_completion("zsh", sandbox)
          fake = "#{sandbox}/fakebin"
          File.write(fake, "#!/usr/bin/env bash\nprintf '%s\\n' 'co:lon'\n")
          File.chmod(fake, 0o755)
          out = run_shell("zsh", sandbox, <<-ZSH)
            _describe() {
              shift; shift
              local arr_name="$1"
              print -rl -- "${(@P)arr_name}"
            }
            compdef() { :; }

            source #{gen_completion("zsh", sandbox)}

            words=(#{fake} run --preset co)
            CURRENT=4
            _demo
            ZSH

          out.should contain "co\\:lon"
          out.should_not match(/^co:lon$/m)
        end
      end
    end
  end
end
