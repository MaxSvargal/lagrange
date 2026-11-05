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

if ! output=$(cd "$dir" && GATEHOUSE_ACTOR=agent mix precommit 2>&1); then
  printf '%s\n' "$output" >&2
  exit 2
fi
