#!/usr/bin/env bash
# Runs `mix precommit --json` on the commit background-gate.sh
# queued for the checkout $1 and appends its verdict, keyed by the commit's
# tree, to the verdict record (testing/FR-1033). One worker per checkout
# holds a lock; a commit queued meanwhile replaces the one waiting, so only
# the newest waiting commit is judged next. A run only the environment
# failed (a step ended `environment`, or exit 75) records `inconclusive`,
# which no reader takes for a verdict. The gate runs in a shadow
# worktree at the commit, with the checkout's deps/ and a copy-on-write
# clone of its _build/, so the agent's edits after the commit do not reach it.
# Each run keeps its whole output in gate.<key>.log beside the queue files and a failed
# verdict names it; a failed run also removes the shadow _build/, so the next run clones
# the checkout's build again and not a copy that failed or was torn mid-compile.
# `mix precommit` sends the tree to the gate host first and runs here only on
# an overflow (testing/FR-1616, `Gatehouse.GateSlot.Offload`).
set -u

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=gate-lib.sh
. "$here/gate-lib.sh"

dir=$1
record=$(verdict_record "$dir") || exit 0
queue=$(dirname "$record")/background
key=$(printf '%s' "$dir" | cksum | cut -d' ' -f1)
want="$queue/want.$key"
lock="$queue/lock.$key"
shadow="${TMPDIR:-/tmp}"
shadow="${shadow%/}/gatehouse-shadow-$key"
gate_log="$queue/gate.$key.log"

# A lock whose holder is gone is taken over.
if ! mkdir "$lock" 2>/dev/null; then
  holder=$(cat "$lock/pid" 2>/dev/null)
  if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then exit 0; fi
  rm -rf "$lock"
  mkdir "$lock" 2>/dev/null || exit 0
fi
printf '%s\n' "$$" >"$lock/pid"
trap 'rm -rf "$lock"' EXIT

# Temporary worktrees of dead owners go before the first step (testing/FR-1232).
(cd "$dir" && mix gatehouse.reap_worktrees) >/dev/null 2>&1 || true

checkout() {
  if [ -d "$shadow/.git" ] || [ -f "$shadow/.git" ]; then
    git -C "$shadow" checkout -q --detach -f "$1" && git -C "$shadow" clean -fdq || return 1
  else
    rm -rf "$shadow"
    git -C "$dir" worktree prune
    git -C "$dir" worktree add -q --detach "$shadow" "$1" || return 1
    if [ -d "$dir/_build" ]; then
      cp -c -p -R "$dir/_build" "$shadow/_build" 2>/dev/null ||
        cp --reflink=auto -p -R "$dir/_build" "$shadow/_build" 2>/dev/null ||
        cp -p -R "$dir/_build" "$shadow/_build"
    fi
  fi
  # A project that names its deps by path from its root (`deps/lagrange`) finds them in the shadow too.
  if [ -d "$dir/deps" ] && [ ! -e "$shadow/deps" ]; then ln -s "$dir/deps" "$shadow/deps"; fi
  relink
}

# Mix links a dependency's priv/, include/ or src/ from _build by a relative
# path (testing/FR-1175). Each link that dangles in the shadow is pointed at
# the absolute directory its twin in the checkout resolves to.
relink() {
  local link twin
  for link in "$shadow"/_build/*/lib/*/*; do
    [ -L "$link" ] && [ ! -e "$link" ] || continue
    twin=$(cd -P "$dir/${link#"$shadow"/}" 2>/dev/null && pwd) || continue
    rm -f "$link" && ln -s "$twin" "$link"
  done
}

judge() {
  local commit=$1 tree out status failed steps environment verdict
  tree=$(git -C "$dir" rev-parse "$commit^{tree}") || return 0
  ! verdict_stands "$dir" "$record" "$tree" >/dev/null || return 0
  checkout "$commit" || return 0

  out=$(
    cd "$shadow" || exit 1
    unset MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS
    [ -d "$dir/deps" ] && export MIX_DEPS_PATH="$dir/deps"
    kit_export "$dir"
    GATEHOUSE_ACTOR=agent mix precommit --json 2>&1
  )
  status=$?
  printf '%s\n' "$out" >"$gate_log"

  steps='def first: (.findings // [])[0]
      | if . == null then "no finding printed"
        else ([.file, .line] | map(select(. != null) | tostring) | join(":")) as $at
          | (if $at == "" then "" else $at + ": " end) + (.message | split("\n")[0])
        end;
    [inputs | fromjson? // empty | objects | select(.status == "failed" or .status == "blocked"
      or .status == "environment")]'
  failed=$(jq -cnR "$steps"' | map(select(.status != "environment" and .kind != "environment")
    | {step: .name, finding: first})' <<<"$out")
  environment=$(jq -cnR "$steps"' | map(select(.status == "environment" or .kind == "environment")
    | {step: .name, finding: ((if .status == "environment" then .kind + ": " else "" end) + first)})' <<<"$out")

  verdict=ok
  if [ "$failed" != "[]" ]; then
    verdict=failed
  elif [ "$status" -ne 0 ]; then
    # testing/FR-1059: a run only the environment failed (exit 75) judged
    # the shadow's machine, not the tree; it is no verdict.
    if [ "$environment" != "[]" ] || [ "$status" -eq 75 ]; then
      verdict=inconclusive
      failed=$environment
    else
      verdict=failed
    fi
    if [ "$failed" = "[]" ]; then
      failed=$(jq -cn --arg log "$gate_log" --arg line "$(grep -v '^[[:space:]]*$' <<<"$out" | tail -n 1)" \
        '[{step: "mix gatehouse.run precommit", finding: ($line + " (log " + $log + ")")}]')
    fi
  fi

  logname=""
  [ "$verdict" = ok ] || { logname="$gate_log"; rm -rf "$shadow/_build"; }
  jq -cn --arg tree "$tree" --arg commit "$commit" --argjson failed "$failed" --arg status "$verdict" \
    --arg log "$logname" '{tree: $tree, gate: "precommit", status: $status,
      commit: $commit, at: (now | todate), failed: $failed}
    + (if $log == "" then {} else {log: $log} end)' >>"$record"
}

done_commit=""
while :; do
  next=$(cat "$want" 2>/dev/null)
  if [ -z "$next" ] || [ "$next" = "$done_commit" ]; then
    rm -rf "$lock"
    trap - EXIT
    # A commit queued while the lock was being released starts a new worker.
    next=$(cat "$want" 2>/dev/null)
    [ -n "$next" ] && [ "$next" != "$done_commit" ] && exec "$0" "$dir"
    exit 0
  fi
  judge "$next"
  done_commit=$next
done
