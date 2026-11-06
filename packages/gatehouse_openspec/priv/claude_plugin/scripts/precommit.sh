#!/usr/bin/env bash
# PreToolUse on Bash: the front of the commit gate (testing/FR-1033). Each
# `git commit` of the command is graded in the checkout it commits in, read
# from its -C options, else the hook's cwd (verification/FR-1050); a commit
# into a directory with no .gatehouse.exs above it passes. In each such
# checkout the commit is refused when the commit it builds on holds a red
# precommit verdict, naming that commit, its failed steps and the first
# finding of each; `--amend` builds on the red commit's parent, so it is how
# the agent repairs one. Then the guards that judge who wrote what run with
# GATEHOUSE_ACTOR=agent, `readonly` and `test_integrity`, and a failure
# blocks the commit with its report. The rest of `mix precommit` runs after
# the commit, from background-gate.sh.
set -u

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=gate-lib.sh
. "$here/gate-lib.sh"

input=$(cat)
command=$(jq -r '.tool_input.command // ""' <<<"$input")
roots=$(commit_dirs "$command" "$(jq -r '.cwd // ""' <<<"$input")" | gated_roots)
[ -n "$roots" ] || exit 0

parent=HEAD
grep -Eq '(^|[[:space:]])--amend([[:space:]]|$)' <<<"$command" && parent=HEAD^

grade() {
  local dir=$1 tree record verdict step output

  if tree=$(git -C "$dir" rev-parse -q --verify "$parent^{tree}" 2>/dev/null) &&
    record=$(verdict_record "$dir"); then
    verdict=$(last_verdict "$record" "$tree" precommit)

    if [ -n "$verdict" ] && [ "$(jq -r '.status' <<<"$verdict")" = failed ]; then
      jq -r '
        "Refused: commit \(.commit[0:12]) has a red precommit verdict, and a commit on top of it would carry the break.",
        (.failed[] | "  \(.step): \(.finding)"),
        "Fix the findings and run `git commit --amend`, which replaces the red commit."
      ' <<<"$verdict" >&2
      return 2
    fi
  fi

  for step in readonly test_integrity; do
    if ! output=$(cd "$dir" && GATEHOUSE_ACTOR=agent mix gatehouse.step "$step" 2>&1); then
      printf '%s\n' "$output" >&2
      return 2
    fi
  done
}

status=0
while IFS= read -r dir; do
  grade "$dir" || status=2
done <<<"$roots"
exit "$status"
