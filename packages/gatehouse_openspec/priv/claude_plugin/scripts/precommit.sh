#!/usr/bin/env bash
# PreToolUse on Bash: a `git commit` in a project with a .gatehouse.exs runs
# `mix precommit` first, and a failure blocks the commit with its report.
# GATEHOUSE_ACTOR=agent tells the diff checks the commit is an agent's.
set -u

input=$(cat)
command=$(jq -r '.tool_input.command // ""' <<<"$input")
dir=$(jq -r '.cwd // ""' <<<"$input")

grep -Eq '(^|[^[:alnum:]_-])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+commit([[:space:]]|$)' <<<"$command" || exit 0

[ -n "$dir" ] || dir=$PWD
while [ "$dir" != / ] && [ ! -f "$dir/.gatehouse.exs" ]; do dir=$(dirname "$dir"); done
[ -f "$dir/.gatehouse.exs" ] || exit 0

# verification/FR-1106: a blocked commit is one friction ledger row, written
# by gatehouse's helper beside this plugin or in the project; never the command.
record() {
  local here helper
  here=$(cd "$(dirname "$0")" && pwd)
  for helper in "$here/../../../../gatehouse/priv/githooks/friction-record" \
    "$dir/deps/gatehouse/priv/githooks/friction-record" \
    "$dir/packages/gatehouse/priv/githooks/friction-record"; do
    if [ -x "$helper" ]; then
      (cd "$dir" && "$helper" plugin:precommit plugin:precommit:mix-precommit \
        "fix the failed steps above; \`mix fix\` runs the mechanical ones")
      return 0
    fi
  done
}

if ! output=$(cd "$dir" && GATEHOUSE_ACTOR=agent mix precommit 2>&1); then
  record
  printf '%s\n' "$output" >&2
  exit 2
fi
