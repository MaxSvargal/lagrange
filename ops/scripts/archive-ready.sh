#!/usr/bin/env bash
#
# Archive the changes whose tasks are all ticked, in the order their deltas
# apply cleanly, then regenerate what archiving leaves stale.
#
# Archiving is the commit point of the spec and a person's act
# (openspec/config.yaml, operations.archive). This script is the tool that
# act uses; an agent does not run it, because it writes openspec/specs/**.
#
# For each change it refuses unless every task is ticked and no scenario test
# is left under contract/ (the promotion step of the openspec-archive-change
# skill), then runs `openspec archive <change> -y`, which folds the delta into
# the living spec and moves the change to changes/archive/<date>-<change>.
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
#
# Afterwards (printed again at the end): key the eight unlinked scenarios,
# write the Purpose of the new coding-loop spec, decide the spec byte rows,
# then run `mix openspec.check`.
set -euo pipefail

cd "$(dirname "$0")/../.."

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
refs=ops/baselines/spec_refs.baseline

die() {
  echo "!! $*" >&2
  exit 1
}

archived() {
  # An already archived change leaves a dated directory behind.
  local found
  found="$(find "$changes/archive" -maxdepth 1 -type d -name "*-$1" | head -n 1)"
  [ -n "$found" ]
}

check_ready() {
  local name="$1" dir="$changes/$1" open
  [ -d "$dir" ] || die "$name: no directory $dir"
  [ -f "$dir/tasks.md" ] || die "$name: no tasks.md"
  open="$(grep -c '^[[:space:]]*- \[ \]' "$dir/tasks.md" || true)"
  [ "$open" = "0" ] || die "$name: $open task(s) still open"
  [ ! -d "$dir/contract" ] || die "$name: contract/ holds scenario tests; promote them first (skill step 5)"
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

hold=hold-model-limits-for-an-unknown-region-or-price

for name in "${ORDER[@]}"; do
  if [ ! -d "$changes/$name" ] && archived "$name"; then
    echo "-- $name: already archived"
    continue
  fi
  check_ready "$name"
  if [ "$dry" = "1" ]; then
    echo "-- $name: ready"
    continue
  fi
  if [ "$name" = "$hold" ] &&
    ! grep -F 'an unmapped region boots with a warning' openspec/specs/model-access/spec.md >/dev/null; then
    echo "== $name: replacing model-access/FR-063 first"
    splice_modified "$changes/$name/specs/model-access/spec.md" 'model-access/FR-063' openspec/specs/model-access/spec.md
  fi
  echo "== archiving $name"
  openspec archive "$name" -y
done

[ "$dry" = "1" ] && exit 0

# Two scenario fixtures in engine/FR-562 and engine/FR-557 name illustrative modules.
grep -Fx 'Shop.MonthClose' "$refs" >/dev/null || sed -i.bak 's/^Shop\.Orders$/Shop.MonthClose\nShop.Orders/' "$refs"
grep -Fx 'Shop.ReferenceCapture' "$refs" >/dev/null || sed -i.bak 's/^Shop\.Orders$/Shop.Orders\nShop.ReferenceCapture/' "$refs"
rm -f "$refs.bak"

mix gatehouse.openspec.archive_index --write
mix gatehouse.openspec.lock --write

cat <<'EOF'

Archived. Still to do by hand, then run `mix openspec.check`:
  1. Key the eight scenarios that have no test keyed by them: testing/FR-1002/S1,S2
     (packages/gatehouse/test/mix/tasks/gatehouse_install_test.exs) and testing/FR-1003/S1,S2,S4,S5,S6,S7
     (packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs), each with
     `@tag scenario: "<id>"`; or give each a row in ops/baselines/unlinked_scenarios.baseline.
  2. Replace the TBD Purpose of openspec/specs/coding-loop/spec.md.
  3. Spec bytes only report. Raise nothing, or run `mix gatehouse.openspec.bytes --reset`
     (it also adds the coding-loop row).
  4. Decide the two open SCRs in keep-the-package-suites-honest and version-the-public-surface.
EOF
