---
status: draft
---

## Why

Owner, 2026-12-07 (translated): "Yes, take them all. Some already have specs; update them and take them into work."
This answers the orchestrator's 11 proposals to speed up precommit, automate and improve the platform. This is the one
about work that sits on a branch nobody runs.

The alert it would use is `packages/lagrange_loop/lib/lagrange/loop/inbox.ex:52`; the measured facts are under `## Evidence`.

## Evidence

- Axonn commit `108e14356` ("Hold the run activity predicate in Axonn", 2026-12-04) lived only on branch
  `orch/pin-dad52d-1204` for three days. Lagrange `e4941c1f34` had removed `LagrangeWeb.Shell.Live.Activity`, saying
  "Axonn holds its own"; Axonn's main did not hold it, so the pin bump of 2026-12-07 failed to compile.
- No command listed that branch. `mix gatehouse.branches` (`coding-loop/FR-401`) is approved and unbuilt and lists
  `lane/*` only; the sweep (`coding-loop/FR-828`, `FR-829`) acts on branches `main` already holds. This branch was the
  other kind: commits `main` does not hold, with no loop and no lane open.
- The inbox already carries alerts that name an owner and a key (`Lagrange.Loop.Inbox.alert/3`,
  `packages/lagrange_loop/lib/lagrange/loop/inbox.ex:52`; one use at `after_landing.ex:71`).

### Open changes matched

- `sweep-unmerged-branches-whose-changes-main-holds` (approved, `coding-loop/FR-828`, `FR-829`): branches `main` holds.
  Cited, not edited; this change covers the complement.
- `show-branch-drift-against-main` (approved, `coding-loop/FR-401`): drift of `lane/*`. Cited, not edited; its rows are
  not needed here.
- `keep-the-inbox-to-decisions`: the inbox holds decisions only; a stranded branch is one (keep, land or drop).
  Cited, not edited.
- `claim-a-change-for-a-named-branch`, `hand-a-claim-to-its-holders-descendant-branch`: claim refs, read here to decide
  "no open loop". Cited, not edited.
- No draft matched `stranded` as a branch alert.

## What Changes

- **`coding-loop/FR-2127`: a branch holding commits `main` lacks, older than a day, with no open loop or lane, opens an
  inbox item for its owner.** For each remote branch other than `main`, `green` and `archive/*`, the loop's steward
  pass lists the commits `git cherry` marks as not held by `main` (so a rebased or cherry-picked copy counts as held).
  A branch with at least one such commit whose tip is over a day old, with no `refs/claims/*` ref, no loop run and no
  lane worktree naming it, opens one item keyed by branch and tip, addressed to the branch's owner (the loop that
  pushed it, else the tip's author), naming the branch, the commits' subjects and the three answers: land, keep or
  drop. The item closes when `main` holds the commits, the branch moves or a loop opens on it. Nothing is merged,
  moved or deleted.

## Non-Goals

- Moving or archiving a branch (`coding-loop/FR-829`).
- Drift columns (`coding-loop/FR-401`).

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2127` (added).

## Consumers

- Every loop host's steward pass. Cost: one `git cherry` per remote branch per pass, limited to branches whose tip is
  over a day old. Escape hatch: a person drops the branch, or the item's answer "keep" records a keep row that silences
  the key until the tip moves.

## Impact

- lagrange_loop: a new `Lagrange.Loop.Stranded`, the steward pass's call, `test/lagrange/loop/stranded_test.exs`.
