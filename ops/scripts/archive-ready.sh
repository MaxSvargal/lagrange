#!/usr/bin/env bash
#
# Archive the changes whose tasks are all ticked and whose verify has passed,
# in the order their deltas apply cleanly, then regenerate what archiving
# leaves stale.
#
# Archiving is the commit point of the spec and a person's act
# (openspec/config.yaml, operations.archive). This script is the tool that
# act uses; an agent does not run it, because it writes openspec/specs/**.
#
# A change is ready when all of these hold, and the first that fails is its
# reason for dropping out:
#   1. every task is ticked and no scenario test is left under contract/ (the
#      promotion step of the openspec-archive-change skill);
#   2. its verify has passed (verification/FR-1077): `mix gatehouse.openspec.
#      ash_verify <change> --strict --format json` leaves no remaining work,
#      no scope creep and nothing it cannot grade, save the scenarios whose
#      test is no longer under the change's contract/. The grader looks for
#      a scenario's test there, and archiving promotes the tests into the
#      packages, so it reports each promoted scenario as "does not exist".
#      The script runs the test file the contract names for each such
#      scenario, in its package, and requires it to pass. A change with a
#      contract in proposed/ is refused, since its contract awaits a
#      person's approval; a change with no contract.yaml is graded by
#      `openspec validate --strict` only when its schema is lagrange-minimal,
#      which has no contract, and is refused otherwise;
#   3. every change it depends on, among those this script archives, is ready
#      or already archived;
#   4. a capability it creates has a Purpose text in purpose_of below, so no
#      "TBD" Purpose lands.
# A dropped change stays in changes/; the script archives the rest.
#
# `mix gatehouse.openspec.archive <change>` runs `openspec archive`, which
# folds the delta into the living spec and moves the change to
# changes/archive/<date>-<change>, then writes the archive index and the
# obligation lock.
#
# One change cannot go through the CLI as written. hold-model-limits-for-an-
# unknown-region-or-price MODIFIES model-access/FR-063 and turns scenario S2
# around (a boot stop becomes a warning). The CLI refuses a MODIFIED block
# that lacks a scenario title the living requirement holds, and S2's title
# changes, so the script first replaces that one requirement block with the
# delta's block, which is what the MODIFIED section means. The CLI then reads
# the block as already synced and applies the delta's ADDED section.
#
# Usage: ops/scripts/archive-ready.sh [--dry-run]
#   --dry-run  grades each change and lists the ready ones and the dropped
#              ones with their reasons; archives nothing and writes nothing.
set -euo pipefail

cd "$(dirname "$0")/../.."
root="$PWD"

command -v jq >/dev/null || {
  echo "!! jq is needed to read the verify result" >&2
  exit 1
}

# One run at a time: two runs share the build directory and the test
# databases, and each makes the other's scenario tests fail.
lock="${TMPDIR:-/tmp}/archive-ready.$(printf '%s' "$root" | cksum | cut -d' ' -f1).lock"
mkdir "$lock" 2>/dev/null || {
  echo "!! another archive-ready.sh run holds $lock; wait for it, or remove the directory if no run is live" >&2
  exit 1
}
trap 'rmdir "$lock"' EXIT

# Dependency order. Two pairs are order-sensitive, because the later change
# edits a requirement the earlier one adds: keep-model-data-in-region before
# hold-model-limits-for-an-unknown-region-or-price (model-access/FR-063), and
# prepare-the-checkout-a-session-opens before prepare-a-worktree-once-per-lock
# (testing/FR-1003).
ORDER=(
  act-for-a-person-through-ash-actions
  route-effects-by-commit-point
  split-the-flow-runtime-from-agent-words
  configure-flows-as-rows-over-coded-steps
  park-a-flow-on-a-spent-bound
  keep-the-package-suites-honest
  close-the-tenant-gaps-of-durable-listeners
  admit-a-product-with-its-own-access-model
  let-a-product-rule-its-members-sign-in
  keep-model-data-in-region
  hold-model-limits-for-an-unknown-region-or-price
  prepare-the-checkout-a-session-opens
  prepare-a-worktree-once-per-lock
  stop-a-push-that-breaks-a-product
  derive-screens-from-declarations
  ceiling-design-size-and-derive-inventories
  derive-the-roadmap-from-change-metadata
  grade-what-an-agent-changed
  version-the-public-surface
  install-the-skills-into-claude-code-and-cursor
  bring-the-agent-docs-under-their-ceilings
)

dry=0
[ "${1:-}" = "--dry-run" ] && dry=1

changes=openspec/changes
hold="hold-model-limits-for-an-unknown-region-or-price"

# Set by a failing gate; the reason a change is not ready.
reason=""

die() {
  echo "!! $*" >&2
  exit 1
}

archived() {
  # An already archived change leaves a dated directory behind.
  local d
  for d in "$changes"/archive/*-"$1"; do
    [ -d "$d" ] && return 0
  done
  return 1
}

# The Purpose of a capability this script creates: one or two sentences.
# Add an entry before archiving a change that creates another capability.
purpose_of() {
  case "$1" in
    coding-loop)
      printf '%s' "The coding loop runs a change through an agent from a person's chat, within limits the person sets: the orchestrator skill, the lane protocol and the loop's MCP server. This spec holds the loop's requirements that have landed so far, starting with installing the shipped skills and the loop's MCP entry for Claude Code and Cursor."
      ;;
    *)
      return 1
      ;;
  esac
}

# The capabilities `$1`'s delta creates, one per line: its specs/ folders
# that no living spec has.
new_capabilities() {
  local dir cap
  for dir in "$changes/$1"/specs/*/; do
    [ -d "$dir" ] || continue
    cap="$(basename "$dir")"
    [ -d "openspec/specs/$cap" ] || echo "$cap"
  done
}

# The changes `$1` depends on, one per line (`depends_on: [a, b]`).
dependencies() {
  sed -n 's/^depends_on: *\[\(.*\)\].*/\1/p' "$changes/$1/.openspec.yaml" | tr ',' '\n' | tr -d ' '
}

schema_of() {
  sed -n 's/^schema: *//p' "$changes/$1/.openspec.yaml"
}

# "id<TAB>app<TAB>test" per scenario of `$1`'s contract.yaml.
contract_scenarios() {
  awk '
    /^scenarios:/ { inside = 1; next }
    /^[a-z_]+:/ { inside = 0 }
    !inside { next }
    /^[[:space:]]*- id:/ { if (id != "") print id "\t" app "\t" test; id = $3; app = ""; test = ""; next }
    /^[[:space:]]+test:/ { test = $2 }
    /^[[:space:]]+app:/ { app = $2 }
    END { if (id != "") print id "\t" app "\t" test }
  ' "$changes/$1/contract.yaml"
}

# 0 when the test file a promoted scenario names passes in its package.
scenario_test_passes() {
  local app="$1" file="$2" dir out first status=0
  if [ -z "$app" ]; then
    dir=.
  elif [ -d "packages/$app" ]; then
    dir="packages/$app"
  elif [ -d "$app" ]; then
    dir="$app"
  elif [ "$app" = "lagrange_ops" ] && [ -f ops/mix.exs ] && grep -q 'app: :lagrange_ops' ops/mix.exs; then
    # The ops project is named for its OTP app but lives in `ops/`.
    dir=ops
  else
    reason="scenario test $file names app $app, which is no directory here"
    return 1
  fi
  [ -f "$dir/$file" ] || {
    reason="scenario test $dir/$file does not exist"
    return 1
  }
  out="$(cd "$dir" && MIX_DEPS_PATH="$root/deps" mix test "$file" 2>&1)" || status=$?
  if [ "$status" != "0" ]; then
    first="$(printf '%s\n' "$out" | grep -E '^ +[0-9]+\) ' | sed 's/^ *//' | head -n 1 || true)"
    reason="scenario test $dir/$file failed ($(printf '%s\n' "$out" | tail -n 1); first: $first)"
    return 1
  fi
}

# Verify gate: 0 when the change's verify has passed, else sets `reason`.
verified() {
  local name="$1" dir="$changes/$1" json status=0 bad id app file seen=""
  if [ -f "$dir/proposed/contract.yaml" ]; then
    reason="a contract awaits a person's sign-off in proposed/ (mix gatehouse.openspec.approve)"
    return 1
  fi
  if [ -f "$dir/contract.yaml" ]; then
    # ash_verify records its scenario run under .loop/runs; a grading run leaves nothing behind.
    local record=".loop/runs/$name.scenarios.json" had_record=0
    [ -e "$record" ] && had_record=1
    json="$(mix gatehouse.openspec.ash_verify "$name" --strict --format json 2>/dev/null)" || status=$?
    if [ "$had_record" = "0" ]; then
      rm -f "$record"
      rmdir .loop/runs .loop 2>/dev/null || true
    fi
    json="$(printf '%s\n' "$json" | sed -n '/^{/,$p')"
    [ -n "$json" ] || {
      reason="ash_verify printed no result (exit $status)"
      return 1
    }
    bad="$(printf '%s\n' "$json" | jq -r '
      ([.remaining_work[]?, .scope_creep[]?, .scope_creep_foreign[]?, .unconfirmed[]?,
        .missing_capabilities[]?, .unknown_capabilities[]?, .unknown_resources[]?,
        .ungraded_keys[]?, .order_dependent[]?] | length) as $open
      | ([.ungradeable[]? | select((.criterion | startswith("scenario:") | not)
          or (.reason | endswith("does not exist") | not))] | length) as $stuck
      | if .states_nothing then "it states nothing a grader can settle"
        elif $open > 0 then "\($open) criteria are unmet, unconfirmed or beyond the contract"
        elif $stuck > 0 then "\($stuck) criteria cannot be graded"
        else empty end')"
    if [ -n "$bad" ]; then
      reason="verify did not pass: $bad (mix gatehouse.openspec.ash_verify $name --strict)"
      return 1
    fi
    # What the grader cannot locate was promoted out of contract/; run it where it lives.
    for id in $(printf '%s\n' "$json" | jq -r '.ungradeable[]? | .criterion | sub("^scenario:"; "")'); do
      app="$(contract_scenarios "$name" | awk -F'\t' -v id="$id" '$1 == id { print $2 }')"
      file="$(contract_scenarios "$name" | awk -F'\t' -v id="$id" '$1 == id { print $3 }')"
      case " $seen " in
        *" $app:$file "*) continue ;;
      esac
      seen="$seen $app:$file"
      scenario_test_passes "$app" "$file" || return 1
    done
    return 0
  fi
  if [ "$(schema_of "$name")" = "lagrange-minimal" ]; then
    json="$(openspec validate "$name" --strict 2>&1)" || status=$?
    if [ "$status" != "0" ]; then
      reason="openspec validate --strict failed ($(printf '%s\n' "$json" | tail -n 1))"
      return 1
    fi
    return 0
  fi
  reason="no contract.yaml, so verify cannot grade it"
  return 1
}

# 0 when `$1` can be archived now, else sets `reason`.
ready() {
  local name="$1" dir="$changes/$1" open dep cap
  [ -d "$dir" ] || {
    reason="no directory $dir"
    return 1
  }
  [ -f "$dir/tasks.md" ] || {
    reason="no tasks.md"
    return 1
  }
  open="$(grep -c '^[[:space:]]*- \[ \]' "$dir/tasks.md" || true)"
  [ "$open" = "0" ] || {
    reason="$open task(s) still open"
    return 1
  }
  [ ! -d "$dir/contract" ] || {
    reason="contract/ holds scenario tests; promote them first (skill step 5)"
    return 1
  }
  for dep in $(dependencies "$name"); do
    case " ${ORDER[*]} " in
      *" $dep "*)
        archived "$dep" || case " $ready_list " in
          *" $dep "*) ;;
          *)
            reason="needs $dep archived first, and $dep is not ready"
            return 1
            ;;
        esac
        ;;
    esac
  done
  for cap in $(new_capabilities "$name"); do
    purpose_of "$cap" >/dev/null || {
      reason="creates capability $cap, which has no Purpose text in purpose_of"
      return 1
    }
  done
  verified "$name"
}

# Replace the requirement block `$2` in spec `$3` with the MODIFIED section of delta `$1`.
splice_modified() {
  local delta="$1" id="$2" spec="$3" block tmp
  block="$(mktemp)"
  tmp="$(mktemp)"
  awk '/^## MODIFIED Requirements/ { m = 1; next } /^## / { m = 0 } m && (NF || seen) { seen = 1; print }' "$delta" >"$block"
  [ -s "$block" ] || die "no MODIFIED section in $delta"
  awk -v id="$id" -v repl="$block" '
    BEGIN { while ((getline line < repl) > 0) text = text line "\n" }
    $0 ~ "^### Requirement: `" id "`" { printf "%s", text; skip = 1; found = 1; next }
    skip && (/^### Requirement:/ || /^## /) { skip = 0 }
    !skip { print }
    END { if (!found) exit 3 }
  ' "$spec" >"$tmp" || die "requirement $id not found in $spec"
  cat "$tmp" >"$spec"
  rm -f "$block" "$tmp"
}

# Replace the Purpose the CLI writes for a new capability with its real text.
set_purpose() {
  local cap="$1" spec="openspec/specs/$1/spec.md" text tmp
  text="$(purpose_of "$cap")"
  tmp="$(mktemp)"
  awk -v text="$text" '
    /^## Purpose/ { print; print ""; print text; print ""; skip = 1; next }
    skip && /^## / { skip = 0 }
    !skip { print }
  ' "$spec" >"$tmp"
  cat "$tmp" >"$spec"
  rm -f "$tmp"
  if grep -F 'TBD' "$spec" >/dev/null; then
    die "$spec still holds a TBD Purpose"
  fi
}

# Grade every change first, in order, so a change that depends on a dropped one
# drops out too; nothing is archived on a tree the grading did not see.
ready_list=""
dropped=""
for name in "${ORDER[@]}"; do
  if [ ! -d "$changes/$name" ] && archived "$name"; then
    echo "-- $name: already archived"
    continue
  fi
  reason=""
  if ready "$name"; then
    echo "-- $name: ready"
    ready_list="$ready_list $name"
  else
    echo "-- $name: NOT READY, $reason"
    dropped="$dropped
   $name: $reason"
  fi
done

count="$(printf '%s\n' $ready_list | grep -c . || true)"
echo
echo "$count change(s) ready."
if [ -n "$dropped" ]; then
  echo "Dropped, still in $changes/:$dropped"
fi

[ "$dry" = "1" ] && exit 0

for name in $ready_list; do
  new="$(new_capabilities "$name")"
  if [ "$name" = "$hold" ] &&
    ! grep -F 'an unmapped region boots with a warning' openspec/specs/model-access/spec.md >/dev/null; then
    echo "== $name: replacing model-access/FR-063 first"
    splice_modified "$changes/$name/specs/model-access/spec.md" 'model-access/FR-063' openspec/specs/model-access/spec.md
  fi
  echo "== archiving $name"
  mix gatehouse.openspec.archive "$name"
  for cap in $new; do
    echo "== $name: writing the Purpose of $cap"
    set_purpose "$cap"
  done
done

cat <<'EOF'

Archived. Then run `mix openspec.check`. What it may still report:
  1. Spec byte ceilings only warn. The over-ceiling specs are the work of the
     change that brings them under their ceilings (testing first).
  2. engine/FR-562 and engine/FR-557 (split-the-flow-runtime-from-agent-words)
     name the illustrative modules Shop.MonthClose and Shop.ReferenceCapture
     in backticks, so spec_refs reports both until the change that narrows
     that wording is archived. They are not baselined.
  3. Decide the two open SCRs in keep-the-package-suites-honest and
     version-the-public-surface.
EOF
