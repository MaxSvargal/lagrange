#!/usr/bin/env bash
# Runs `mix gatehouse.run precommit --json` on the commit background-gate.sh
# queued for the checkout $1 and appends its verdict, keyed by the commit's
# tree, to the verdict record (testing/FR-1033). One worker per checkout
# holds a lock; a commit queued meanwhile replaces the one waiting, so only
# the newest waiting commit is judged next. The gate runs in a shadow
# worktree at the commit, with the checkout's deps/ and a copy-on-write
# clone of its _build/, so the agent's edits after the commit do not reach it.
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

# A lock whose holder is gone is taken over.
if ! mkdir "$lock" 2>/dev/null; then
  holder=$(cat "$lock/pid" 2>/dev/null)
  if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then exit 0; fi
  rm -rf "$lock"
  mkdir "$lock" 2>/dev/null || exit 0
fi
printf '%s\n' "$$" >"$lock/pid"
trap 'rm -rf "$lock"' EXIT

checkout() {
  if [ -d "$shadow/.git" ] || [ -f "$shadow/.git" ]; then
    git -C "$shadow" checkout -q --detach -f "$1" && git -C "$shadow" clean -fdq || return 1
  else
    rm -rf "$shadow"
    git -C "$dir" worktree prune
    git -C "$dir" worktree add -q --detach "$shadow" "$1" || return 1
    if [ -d "$dir/_build" ]; then
      cp -c -R "$dir/_build" "$shadow/_build" 2>/dev/null ||
        cp --reflink=auto -R "$dir/_build" "$shadow/_build" 2>/dev/null ||
        cp -R "$dir/_build" "$shadow/_build"
    fi
  fi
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
  local commit=$1 tree out status failed
  tree=$(git -C "$dir" rev-parse "$commit^{tree}") || return 0
  ! verdict_stands "$dir" "$record" "$tree" >/dev/null || return 0
  checkout "$commit" || return 0

  out=$(
    cd "$shadow" || exit 1
    unset MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS
    [ -d "$dir/deps" ] && export MIX_DEPS_PATH="$dir/deps"
    GATEHOUSE_ACTOR=agent mix gatehouse.run precommit --json 2>&1
  )
  status=$?

  failed=$(jq -cnR '[inputs | fromjson? // empty | objects
    | select(.status == "failed" or .status == "blocked")
    | {step: .name,
       finding: ((.findings // [])[0]
         | if . == null then "no finding printed"
           else ([.file, .line] | map(select(. != null) | tostring) | join(":")) as $at
             | (if $at == "" then "" else $at + ": " end) + (.message | split("\n")[0])
           end)}]' <<<"$out")

  if [ "$status" -ne 0 ] && [ "$failed" = "[]" ]; then
    failed=$(jq -cn --arg line "$(grep -v '^[[:space:]]*$' <<<"$out" | tail -n 1)" \
      '[{step: "mix gatehouse.run precommit", finding: $line}]')
  fi

  jq -cn --arg tree "$tree" --arg commit "$commit" --argjson failed "$failed" \
    '{tree: $tree, gate: "precommit", status: (if $failed == [] then "ok" else "failed" end),
      commit: $commit, at: (now | todate), failed: $failed}' >>"$record"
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
