require "../schema"
require "../tree_walker"
require "../completion_engine"
require "./command_name"

module Faceplate
  module Generators
    module Completion
      extend self

      private FUNC_ESCAPES = {'_' => "__", '-' => "_d", '.' => "_p"}

      private def encode_func_name(name : String) : String
        Generators.validate_command_name(
          name, "completion",
          "the generator splices the name into shell scripts unquoted, so metachars would inject code into the user's shell"
        )
        name.gsub(FUNC_ESCAPES)
      end

      def generate(shell : String, root : Command.class, command_name : String? = nil) : String
        cmd = command_name || root.faceplate_name
        script = case shell
                 when "bash" then bash(cmd)
                 when "zsh"  then zsh(cmd)
                 when "fish" then fish(cmd)
                 else
                   raise ParseError.new("unsupported shell #{shell.inspect}. Try bash, zsh, or fish.")
                 end
        TreeWalker.walk(root, [cmd]) do |_path, klass|
          klass.schema
        end
        script
      end

      private BASH_BODY = <<-'SCRIPT'
        if [ "${BASH_VERSINFO[0]:-0}" -lt 4 ] || { [ "${BASH_VERSINFO[0]:-0}" -eq 4 ] && [ "${BASH_VERSINFO[1]:-0}" -lt 4 ]; }; then
          COMPREPLY=(); return
        fi
        local -
        set -f
        local _fp_lc_set=0 _fp_lc=""
        [ -n "${LC_ALL+x}" ] && { _fp_lc_set=1; _fp_lc="$LC_ALL"; }
        local LC_ALL=C
        local line="${COMP_LINE:0:COMP_POINT}"
        local breaks=""
        [[ "$COMP_WORDBREAKS" == *"="* ]] && breaks+="="
        [[ "$COMP_WORDBREAKS" == *":"* ]] && breaks+=":"
        local lwords=() lfresh="" lopenq="" lbreak=""
        local _i=0 _n=${#line} _ch _cw="" _in="" _oq="" _wb=""
        while ((_i < _n)); do
          _ch=${line:_i:1}
          case "$_ch" in
            [[:space:]])
              if [[ -n "$_in" ]]; then
                lwords+=("$_cw"); _cw=""; _in=""; _oq=""; _wb=""
              fi
              ;;
            \')
              _in=1; ((_i++))
              while ((_i < _n)) && [[ "${line:_i:1}" != "'" ]]; do
                _cw+=${line:_i:1}; ((_i++))
              done
              if ((_i < _n)); then _oq=""; else _oq=1; fi
              ;;
            \")
              _in=1; ((_i++))
              while ((_i < _n)) && [[ "${line:_i:1}" != '"' ]]; do
                if [[ "${line:_i:1}" == '\' ]] && ((_i + 1 < _n)); then
                  case "${line:_i+1:1}" in
                    '"'|'\'|'$'|'`')
                      _cw+=${line:_i+1:1}; ((_i += 2)); continue
                      ;;
                  esac
                fi
                _cw+=${line:_i:1}; ((_i++))
              done
              if ((_i < _n)); then _oq=""; else _oq=1; fi
              ;;
            \\)
              _in=1; ((_i++))
              ((_i < _n)) && _cw+=${line:_i:1}
              ;;
            *)
              _in=1; _cw+=$_ch
              if [[ "$_ch" == [=:] && "$breaks" == *"$_ch"* ]]; then _wb=${#_cw}; fi
              ;;
          esac
          ((_i++))
        done
        if [[ -n "$_in" ]]; then
          lwords+=("$_cw"); lopenq=$_oq; lbreak=$_wb
        else
          lfresh=1
        fi
        local lcur=""
        if [[ -z "$lfresh" && ${#lwords[@]} -gt 0 ]]; then
          lcur="${lwords[-1]}"
        fi
        local cur="$lcur"
        [[ -n "$lbreak" ]] && cur="${lcur:lbreak}"
        local send=("${lwords[@]:1}")
        if [[ -n "$lfresh" ]]; then
          send+=("")
        fi
        if [ "$_fp_lc_set" = 1 ]; then LC_ALL="$_fp_lc"; else unset LC_ALL; fi
        local response candidates=()
        response="$("$1" __faceplate_complete -- "${send[@]}" 2>/dev/null)"
        if [ "$?" -eq 100 ]; then
          COMPREPLY=(); compopt -o default 2>/dev/null; return
        fi
        local _line
        while IFS= read -r _line; do
          candidates+=("${_line%%$'\t'*}")
        done <<< "$response"
        COMPREPLY=()
        local strip="${lcur%"$cur"}"
        local cand tail
        for cand in "${candidates[@]}"; do
          [ -z "$cand" ] && continue
          if [ "${cand:0:${#strip}}" = "$strip" ]; then
            tail="${cand:${#strip}}"
            [ -n "$tail" ] || continue
            if [ "${tail:0:${#cur}}" = "$cur" ]; then
              if [[ -n "$lopenq" ]]; then
                COMPREPLY+=("$tail")
              else
                printf -v tail '%q' "$tail"
                COMPREPLY+=("$tail")
              fi
            fi
          fi
        done
        SCRIPT

      private ZSH_BODY = <<-'SCRIPT'
        local -a entries
        local line name desc out
        out="$("${words[1]}" __faceplate_complete -- "${(Q@)words[2,$CURRENT]}" 2>/dev/null)"
        if [ "$?" -eq 100 ]; then
          compset -P "*="
          _files
          return
        fi
        while IFS= read -r line; do
          [ -z "$line" ] && continue
          name="${line%%$'\t'*}"
          desc="${line#*$'\t'}"
          name="${name//\\/\\\\}"
          name="${name//:/\\:}"
          if [ "$desc" = "$line" ]; then
            entries+=("$name")
          else
            entries+=("$name:$desc")
          fi
        done <<< "$out"
        _describe -V 'value' entries
        SCRIPT

      def bash(command_name : String) : String
        func = "_faceplate_#{encode_func_name(command_name)}"
        <<-SCRIPT + "\n"
          # faceplate-generated bash completion for `#{command_name}`
          # Requires bash 4.4+.
          #{func}() {
          #{BASH_BODY}
          }
          complete -F #{func} #{command_name}
          SCRIPT
      end

      def zsh(command_name : String) : String
        func = "_#{encode_func_name(command_name)}"
        <<-SCRIPT + "\n"
          #compdef #{command_name}
          # faceplate-generated zsh completion for `#{command_name}`
          #{func}() {
          #{ZSH_BODY}
          }
          if [ "$funcstack[1]" = "#{func}" ]; then
            #{func} "$@"
          else
            compdef #{func} #{command_name}
          fi
          SCRIPT
      end

      def fish(command_name : String) : String
        encoded = encode_func_name(command_name)
        func = "__faceplate_complete_#{encoded}"
        cond = "__faceplate_wants_files_#{encoded}"
        <<-SCRIPT + "\n"
          # faceplate-generated fish completion for `#{command_name}`
          function #{func}
            if not commandline --tokens-expanded >/dev/null 2>&1
              return
            end
            set -l tokens (commandline -xpc) (commandline -ct)
            $tokens[1] __faceplate_complete -- $tokens[2..-1] 2>/dev/null
          end
          function #{cond}
            if not commandline --tokens-expanded >/dev/null 2>&1
              return 1
            end
            set -l tokens (commandline -xpc) (commandline -ct)
            $tokens[1] __faceplate_complete -- $tokens[2..-1] >/dev/null 2>&1
            test $status -eq #{::Faceplate::CompletionEngine::FILE_COMPLETION_STATUS}
          end
          complete -c #{command_name} -f -a '(#{func})'
          complete -c #{command_name} -n '#{cond}' -F
          SCRIPT
      end
    end
  end
end
