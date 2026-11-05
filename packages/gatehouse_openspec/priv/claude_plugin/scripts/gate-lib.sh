#!/usr/bin/env bash
# Shared by precommit.sh, background-gate.sh and gate-worker.sh
# (testing/FR-1033). Sourced, never run.

# True when the Bash command runs `git [options] commit`.
is_commit() {
  grep -Eq '(^|[^[:alnum:]_-])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+commit([[:space:]]|$)' <<<"$1"
}

# The directory a `git -C <path> commit` runs in, else the hook's cwd.
commit_dir() {
  local command=$1 cwd=$2 path
  path=$(sed -nE 's/.*git[[:space:]]+(-[^C[:space:]][^[:space:]]*[[:space:]]+)*-C[[:space:]]+("([^"]+)"|'"'"'([^'"'"']+)'"'"'|([^[:space:]]+)).*/\3\4\5/p' <<<"$command" | head -n 1)
  [ -n "$cwd" ] || cwd=$PWD
  case "$path" in
    "") printf '%s\n' "$cwd" ;;
    /*) printf '%s\n' "$path" ;;
    *) printf '%s\n' "$cwd/$path" ;;
  esac
}

# The nearest directory at or above $1 holding .gatehouse.exs; fails when none.
gated_root() {
  local dir=$1
  while [ "$dir" != / ] && [ ! -f "$dir/.gatehouse.exs" ]; do dir=$(dirname "$dir"); done
  [ -f "$dir/.gatehouse.exs" ] && printf '%s\n' "$dir"
}

# The verdict record every worktree of the checkout shares (Gatehouse.Verdicts).
verdict_record() {
  local common
  common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  printf '%s\n' "$common/gatehouse/verdicts.jsonl"
}

# The last `gate` verdict on `tree` in `record`, as one JSON line, or nothing.
last_verdict() {
  local record=$1 tree=$2 gate=$3
  [ -f "$record" ] || return 0
  jq -cnR --arg tree "$tree" --arg gate "$gate" \
    '[inputs | fromjson? // empty | select(.tree == $tree and .gate == $gate)] | last // empty' "$record"
}
