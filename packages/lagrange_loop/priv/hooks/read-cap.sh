#!/usr/bin/env bash
# PreToolUse on Bash in a coder turn, run by turn-waits.sh after its rules
# pass (coding-loop/FR-1933). A command made only of reads (cat, sed -n,
# head, tail, nl, awk, grep, rg, git grep, git show, ls, find, wc and their
# filters, in a pipeline, a chain or a for loop) with no here-document and no
# output redirect is rewritten so that its output stops at a cap of lines and
# one line names the lines cut and how to read a range. The command's exit
# status is kept. Every other call is left as it is: no output, exit 0.
set -u

file_cap=150
list_cap=60

input=$(cat)
command=$(jq -r '.tool_input.command // ""' <<<"$input") || exit 0
[ -n "$command" ] || exit 0

plain=$(printf '%s\n' "$command" | sed -E -e "s/'[^']*'//g" -e 's/"([^"\\]|\\.)*"//g' |
  sed -E -e 's#[0-9&]?>[[:space:]]*/dev/null##g' -e 's#2>&1##g')

case "$plain" in *'<<'* | *'>'* | *'read-cap:'* | *'$('* | *'`'*) exit 0 ;; esac

read_word='^(cat|sed[[:space:]]+-n|head|tail|nl|awk|grep|egrep|rg|ls|find|wc|sort|uniq|cut|tr|column|echo|printf|true|done|for[[:space:]].*[[:space:]]in([[:space:]]|$)|git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+(grep|show)([[:space:]]|$))'
list_word='^(grep|egrep|rg|ls|find|wc|git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+grep)([[:space:]]|$)'
follow='^tail([[:space:]]+[^[:space:]]+)*[[:space:]]+(-[A-Za-z0-9]*[fF]|--follow)([[:space:]]|$)'

first=""
while IFS= read -r segment; do
  segment=$(printf '%s' "$segment" | sed -E -e 's/^[[:space:]]+//' -e 's/[[:space:]]+$//' -e 's/^(do|then)[[:space:]]+//')
  while :; do
    next=$(printf '%s' "$segment" | sed -E \
      -e 's/^\(?[[:space:]]*cd[[:space:]]+[^[:space:]]+[[:space:]]*$//' \
      -e 's/^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*([[:space:]]+|$)//' \
      -e 's/^(env|nice|command|\()([[:space:]]+-[^[:space:]]+)*[[:space:]]*//')
    [ "$next" = "$segment" ] && break
    segment=$next
  done
  [ -z "$segment" ] && continue
  printf '%s\n' "$segment" | grep -Eq -- "$follow" && exit 0
  printf '%s\n' "$segment" | grep -Eq -- "$read_word" || exit 0
  case "$segment" in echo* | printf* | true* | for* | done*) continue ;; esac
  [ -z "$first" ] && first=$segment
done < <(printf '%s\n' "$plain" | sed -E 's/(\|\||&&|;|\||\))/\n/g')

[ -n "$first" ] || exit 0

if printf '%s\n' "$first" | grep -Eq -- "$list_word"; then cap=$list_cap; else cap=$file_cap; fi

capped=$(printf '{ %s\n} 2>&1 | awk -v cap=%s '"'"'NR<=cap{print} END{if(NR>cap) printf "[read-cap: %%d of %%d lines shown; read a range: the Read tool with offset and limit, sed -n A,Bp FILE, or a narrower grep]\\n", cap, NR}'"'"'; (exit "${PIPESTATUS[0]}")' "$command" "$cap")

jq -c --arg command "$capped" '{
  hookSpecificOutput: {
    hookEventName: "PreToolUse",
    permissionDecision: "allow",
    permissionDecisionReason: "read-cap",
    updatedInput: (.tool_input + {command: $command})
  }
}' <<<"$input"
