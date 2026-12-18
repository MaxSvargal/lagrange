#!/usr/bin/env bash
# PreToolUse on Bash: the front of the commit gate (testing/FR-1033). Each
# `git commit` of the command is graded in the checkout it commits in, read
# from its -C options, a `cd` before it and the variables the command
# assigns, else the hook's cwd (verification/FR-1050); a commit into a
# directory with no .gatehouse.exs above it passes, and one whose directory
# the hook cannot expand is refused. In each such
# checkout a commit on one that holds a red precommit verdict is warned of,
# naming that commit, its failed steps and the first
# finding of each; `--amend` builds on the red commit's parent, so it is how
# the agent repairs one. When that commit holds only an `inconclusive` run
# (its environment failed), `mix gatehouse.run precommit` runs in the
# checkout instead; a red verdict or a failure there is printed as a warning
# and the commit goes on. For a session with no actor, the guards that judge
# who wrote what then run with GATEHOUSE_ACTOR=agent (orchestrator when
# LAGRANGE_ORCHESTRATOR=1), `readonly` and
# `test_integrity` in one `mix gatehouse.step` (testing/FR-2170), and a failure blocks the commit with its report; the rest
# of `mix precommit` runs after the commit, from background-gate.sh. On a lane (a branch that is not the base,
# testing/FR-2063) the verdict is not read and nothing runs after the commit:
# only these guards grade it. A
# subagent's command (the input holds agent_id) runs with an actor
# (actor-env.sh), so its commit is the gate (testing/FR-1344): the git
# pre-commit hook runs those guards as steps of the gate, in the commit's own
# checkout, and this hook starts no `mix`.
set -u

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=gate-lib.sh
. "$here/gate-lib.sh"

input=$(cat)
command=$(jq -r '.tool_input.command // ""' <<<"$input")
dirs=$(commit_dirs "$command" "$(jq -r '.cwd // ""' <<<"$input")")
agent=$(jq -r '(.agent_id // "") | tostring' <<<"$input")

# verification/FR-1050: a commit whose directory names a variable, a $( ) or
# a backquote the hook cannot expand is refused; it never guesses a checkout.
unresolved=$(sed -n 's/^unresolved://p' <<<"$dirs")
if [ -n "$unresolved" ]; then
  while IFS= read -r path; do
    printf 'Refused: the commit hook cannot tell which checkout `git -C %s commit` commits in.\n' "$path" >&2
  done <<<"$unresolved"
  printf 'Name it as written on disk: `git -C <absolute path> commit`.\n' >&2
  exit 2
fi

roots=$(gated_roots <<<"$dirs")
[ -n "$roots" ] || exit 0

# verification/FR-1106: a blocked commit is one friction ledger row, written
# by gatehouse's helper beside this plugin or in the project; never the command.
friction() {
  local helper
  for helper in "$here/../../../../gatehouse/priv/githooks/friction-record" \
    "$dir/deps/gatehouse/priv/githooks/friction-record" \
    "$dir/packages/gatehouse/priv/githooks/friction-record"; do
    if [ -x "$helper" ]; then
      (cd "$dir" && "$helper" plugin:precommit "plugin:precommit:$1" "$2")
      return 0
    fi
  done
}

parent=HEAD
grep -Eq '(^|[[:space:]])--amend([[:space:]]|$)' <<<"$command" && parent=HEAD^

grade() {
  local dir=$1 tree record verdict step output

  local lane=""
  [ -n "$agent" ] || ! on_lane "$dir" || lane=1

  if [ -z "$lane" ] && tree=$(git -C "$dir" rev-parse -q --verify "$parent^{tree}" 2>/dev/null) &&
    record=$(verdict_record "$dir"); then
    verdict=$(last_verdict "$record" "$tree" precommit)

    if [ -n "$verdict" ] && [ "$(jq -r '.status' <<<"$verdict")" = failed ]; then
      jq -r '
        "Warning: commit \(.commit[0:12]) has a red precommit verdict; this commit goes on and carries it.",
        (.failed[] | "  \(.step): \(.finding)"),
        "Fix the findings in this or a later commit, or run `git commit --amend` to replace the red commit."
      ' <<<"$verdict" >&2
    fi

    if [ -z "$verdict" ] && [ -z "$agent" ] &&
      [ "$(last_verdict "$record" "$tree" precommit any | jq -r '.status')" = inconclusive ]; then
      printf 'precommit: the verdict on %s is inconclusive (its environment failed); checking this checkout\n' \
        "${tree:0:12}" >&2
      output=$(cd "$dir" && kit_export "$dir" && GATEHOUSE_ACTOR=agent mix gatehouse.run precommit 2>&1)
      case $? in
        0 | 75) ;;
        *)
          printf '%s\n' "$output" | tail -n 40 >&2
          printf 'Warning: precommit fails in this checkout; the commit goes on. Fix the findings above in a later commit.\n' >&2
          ;;
      esac
    fi
  fi

  [ -z "$agent" ] || return 0

  # testing/FR-1033: a session with LAGRANGE_ORCHESTRATOR=1 is the orchestrator, whose guards report.
  local guard_actor=agent
  [ "${LAGRANGE_ORCHESTRATOR:-}" != 1 ] || guard_actor=orchestrator
  if ! output=$(cd "$dir" && kit_export "$dir" && GATEHOUSE_ACTOR=$guard_actor mix gatehouse.step readonly,test_integrity 2>&1); then
    local step blocked
    blocked=$(sed -n -e 's/^readonly: blocked$/readonly/p' -e 's/^test_integrity: blocked$/test_integrity/p' <<<"$output")
    for step in ${blocked:-readonly,test_integrity}; do
      friction "$step" "fix the failed step above; \`mix fix\` runs the mechanical ones"
    done
    printf '%s\n' "$output" >&2
    return 2
  fi
}

status=0
while IFS= read -r dir; do
  grade "$dir" || status=2
done <<<"$roots"
exit "$status"
