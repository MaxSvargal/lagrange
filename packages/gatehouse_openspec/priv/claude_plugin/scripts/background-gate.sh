#!/usr/bin/env bash
# PostToolUse on Bash: the back of the commit gate (testing/FR-1033). After
# a `git commit`, each checkout it committed in (verification/FR-1050) that
# holds a .gatehouse.exs (a directory the hook cannot expand is skipped;
# precommit.sh refused it) has the commit queued for gate-worker.sh, started
# detached, and the hook returns at once. A commit whose tree holds a verdict
# already is not queued again; a green `mix precommit` of the same tree, with
# no tracked file edited since, is that verdict and is named (testing/FR-1113).
# A subagent's commit (the input holds agent_id) ran with an actor, so the
# git pre-commit hook judged it and recorded its verdict (testing/FR-1344);
# nothing is queued for it.
# When the coding loop drives the session
# (GATEHOUSE_LOOP set) nothing starts: the loop runs the gate as each task's
# check.
set -u

[ -z "${GATEHOUSE_LOOP:-}" ] || exit 0

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=gate-lib.sh
. "$here/gate-lib.sh"

input=$(cat)
[ -z "$(jq -r '(.agent_id // "") | tostring' <<<"$input")" ] || exit 0
command=$(jq -r '.tool_input.command // ""' <<<"$input")
roots=$(commit_dirs "$command" "$(jq -r '.cwd // ""' <<<"$input")" | gated_roots)

queue() {
  local dir=$1 commit tree record queue key
  ! on_lane "$dir" || return 0
  commit=$(git -C "$dir" rev-parse -q --verify HEAD) || return 0
  tree=$(git -C "$dir" rev-parse "HEAD^{tree}") || return 0
  record=$(verdict_record "$dir") || return 0
  ! verdict_stands "$dir" "$record" "$tree" || return 0

  queue=$(dirname "$record")/background
  mkdir -p "$queue"
  key=$(printf '%s' "$dir" | cksum | cut -d' ' -f1)
  printf '%s\n' "$commit" >"$queue/want.$key"

  nohup "$here/gate-worker.sh" "$dir" </dev/null >/dev/null 2>&1 &
}

while IFS= read -r dir; do
  [ -z "$dir" ] || queue "$dir"
done <<<"$roots"
exit 0
