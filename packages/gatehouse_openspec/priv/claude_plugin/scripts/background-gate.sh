#!/usr/bin/env bash
# PostToolUse on Bash: the back of the commit gate (testing/FR-1033). After
# a `git commit` in a project with a .gatehouse.exs, the commit is queued for
# gate-worker.sh, started detached, and the hook returns at once. A commit
# whose tree holds a verdict already is not queued again. When the coding
# loop drives the session (GATEHOUSE_LOOP set) nothing starts: the loop runs
# the gate as each task's check.
set -u

[ -z "${GATEHOUSE_LOOP:-}" ] || exit 0

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=gate-lib.sh
. "$here/gate-lib.sh"

input=$(cat)
command=$(jq -r '.tool_input.command // ""' <<<"$input")
is_commit "$command" || exit 0

dir=$(gated_root "$(commit_dir "$command" "$(jq -r '.cwd // ""' <<<"$input")")") || exit 0
commit=$(git -C "$dir" rev-parse -q --verify HEAD) || exit 0
tree=$(git -C "$dir" rev-parse "HEAD^{tree}") || exit 0
record=$(verdict_record "$dir") || exit 0
[ -z "$(last_verdict "$record" "$tree" precommit)" ] || exit 0

queue=$(dirname "$record")/background
mkdir -p "$queue"
key=$(printf '%s' "$dir" | cksum | cut -d' ' -f1)
printf '%s\n' "$commit" >"$queue/want.$key"

nohup "$here/gate-worker.sh" "$dir" </dev/null >/dev/null 2>&1 &
exit 0
