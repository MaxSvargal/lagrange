## Context

See proposal.md - Why. The train queue's `hotfix` verb lives in
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`
(`do_hotfix`, line 1933 on this base). `deployment/FR-1683` (draft) adds a
check of the merged tree before main moves, run on the check host through
`lagrange-lane-gate`, and one retry loop (`hotfix_gate`, its design D3)
for every gate call. This change adds one call to that check.

## Best practices applied

- **Fail fast, cheapest check first.** A build pipeline orders its stages
  by cost so the common faults (format, compile, warnings) end the run
  before the expensive ones start; the platform does this inside one gate
  (`testing/FR-1292`), and the hotfix check is two gates, so the order
  is set between them.
- **One source of truth for a check.** The precommit already decides what
  a diff must pass before a commit; the hotfix check calls it instead of
  listing compile and format commands of its own, so a step added to
  `precommit` later guards hotfixes too.
- **Use the cheap resource for the cheap check.** A precommit takes a
  light lane-gate seat (`light_gate`, `lagrange-lane-gate:456`); a
  `step:` run takes a heavy one (`heavy_gate`, `lagrange-lane-gate:1196`).
  A red found on the light seat leaves the heavy seat to other work.

## Evidence

Read 2026-12-01 in the worktree at `lane/drafts-1201` (base `c612414313`):

- `git log c612414313..016cd9acc1 -- packages/lagrange_loop/test/lagrange/loop/pinned_inputs_test.exs`:
  `0e4845f1ad` (2026-11-30T16:08:37Z, "Take real agent turns off the
  landing path") and `016cd9acc1` (17:13:46Z, "Drop the helpers the
  removed rehearsal tests left unused", 15 deletions in that file only).
- The red at 17:12:21Z: the orchestrator's brief of 2026-12-01, quoting
  `~/orch/trainq/events.log` on dev2 (not read directly).
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1540-1543`:
  `precommit` runs `mix precommit`; `step:NAME` runs
  `mix gatehouse.heavy -- mix gatehouse.step NAME --all`.
- `ops/lib/gates.ex:953-954`: a `suites` step (`affected`) needs
  `compile` and the build writers less `boundary.packages`.
- `ops/lib/gates.ex:716-718`: `boundary.packages` loads each changed
  package's test files with warnings as errors on the diff
  (`verification/FR-1173`); `ops/lib/gates/runs.ex:46-83` runs it.
- `ops/lib/diff_scope.ex:18-19`: the precommit's diff is what differs
  from where HEAD left the base, committed or not, so a seat checked out
  at the merged tree sees the hotfix's whole diff.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:286`:
  `red_steps` reads the failed steps from a gate's summary rows, for any
  gate's log.
- `docs/agents/measurements.md:291`: the local `precommit` median of
  Lagrange loops on dev1 was 161 s (p90 1827 s, n 338), MEASURED
  2026-11-21; the check host's figure is task 1.2's.

## Decisions

### D1. Precommit, then the selected tests, in sequence

`hotfix_gate` is called with `precommit` first; only its exit 0 leads to
the calls `deployment/FR-1683` makes (`step:affected`, and
`step:source_rules` when a rule file changed). Alternative: run both side
by side on a light and a heavy seat. Rejected: a red precommit then still
spends the heavy seat, and the check's wall time is bounded by
`step:affected` either way, so the saving is a few minutes on green runs
only. Alternative: run only `format` and a test compile through `mix:`.
Rejected: it repeats what `precommit` decides and drifts from it.

### D2. The red line

A red precommit logs `HOTFIX-RED NAME STEPS -` with STEPS from
`red_steps` of its log, the form `deployment/FR-1683` uses with `-` for no
test. The fix-forward item and the kept branch are that change's.

### D3. A recheck repeats both

When main moves and `deployment/FR-1683` merges again, the new merged tree
is a new tree, and a precommit judged the old one; its precommit runs
again before its selected tests.

### Reuse record

- `hotfix_gate` and its retry loop (`deployment/FR-1683`, design D3):
  reused for the new call.
- `red_steps` (`lagrange-trainq:286`): reused for STEPS.
- `lagrange-lane-gate REPO precommit`: reused; no new gate route.
- `mix precommit` and `boundary.packages` (`verification/FR-1173`): reused.

## Risks / Trade-offs

- [A green hotfix waits one precommit longer] -> its median is the
  figure task 1.2 measures on the check host; the full prepush that
  proves main after a landing is longer by far. If the figure exceeds the
  `step:affected` run it precedes, D1's side-by-side alternative is the
  next step.
- [Light seats all taken] -> the retry loop of `deployment/FR-1683` waits,
  as for any refusal; the check is never skipped (S3).

## Forward review

### Related changes

`mix gatehouse.openspec.related "hotfix check precommit step affected warnings test files format"`
gives the changes named in the proposal's Overlap.

### Options

Two-way door: one call in one script; dropping it restores the check of
`deployment/FR-1683`.

### Load and time budget

One light precommit per hotfix check; task 1.2 records its seconds on
the check host.

### Complexity

One more gate call per check and per recheck.

### Resource bounds

One light seat for the precommit's duration; no new process on 130.

### Recursion and re-entry

None: the call is inside the existing loop.

### Failure and degraded mode

No verdict is retried by the existing loop; a red is a red check.

### Security and tenancy

n/a: no new input, host or credential.

### Public interface

The `HOTFIX-RED` line may name precommit steps; its form is unchanged.

### Observability

The events log's `HOTFIX-CHECK` and `HOTFIX-RED` lines, as today.

### Second and third step

The land queue's hotfix route (`coding-loop/FR-1621`) can call the same
precommit first when it replaces the train queue's verb.
