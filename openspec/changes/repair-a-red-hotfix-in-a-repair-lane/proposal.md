## Why

On 2026-11-30 two hotfixes went red four times in 38 minutes, and every
red waited for the orchestrator. The train queue's events log on dev2
(`~/orch/trainq/events.log`, as quoted in the orchestrator's brief of
2026-12-01) holds:

- `derivemerge-1130` red at 16:56:13Z and 17:34:26Z;
- `realllm-1130` red at 17:12:21Z and 17:29:41Z.

Two of the four were overload: the checks started at 17:16:23Z and
17:16:24Z ran side by side, and `realllm-1130` failed with Postgres
`too_many_connections` and "could not create the loop's database:
killed". The other two were real, and each was fixed by hand on the
branch (commit times in UTC):

- `realllm-1130` 17:12:21Z: unused functions in
  `packages/lagrange_loop/test/lagrange/loop/pinned_inputs_test.exs`
  failed the test compile. `016cd9acc1` (17:13:46Z) deleted `change/1`
  and `repo/2`, 15 lines, nothing else.
- `derivemerge-1130` 17:34:26Z: stale generator goldens.
  `741a87bd08` (17:46:06Z) added one line to five golden files, and
  `1c9d1d7079` (18:03:39Z) touched the install test after a template
  formatting drift (see `check-every-golden-a-generator-renders`).

By elimination the 16:56:13Z and 17:29:41Z reds are the two overload
ones. Today a hotfix red opens a fix-forward item and nothing else
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:1927-1930`;
the land queue's `coding-loop/FR-1621` keeps that rule). The reactor
starts a fix lane for a `code` red (`coding-loop/FR-355`), but its
classifier calls a red `load` only when every failure is a timeout
(`packages/lagrange_loop/lib/lagrange/loop/verdict_class.ex:11-13`), so a
connection-limit red would be `code` and would start an agent for a fault
no code change fixes. And a fix lane has no rule that stops it from
making a red green by editing the test, the spec or the golden.

## What Changes

- **Split a hotfix red by its tests (`coding-loop/FR-1973`).** A red
  hotfix check or prove whose failed tests all pass alone, or that names
  the database connection limit, is `overload`: the same check runs once
  more, with no agent. A red with a test that fails alone, or a failed
  compile step with findings, starts one repair session per hotfix name
  and tree. A second red of the same tree is `code`.
- **A repair session fixes code, not its oracle (`coding-loop/FR-1974`).**
  The tests that failed alone and the compile findings are the oracle. The
  session's diff may not change a test file (except deleting a definition
  the log's compiler warning names unused), a living spec, a
  `contract.yaml` or a golden file (except goldens the record task of
  `testing/FR-1640` wrote). Two sessions per hotfix name at most.
- **The repair's lines are mutation-tested before requeue
  (`coding-loop/FR-1975`).** `mix gatehouse.mutate --base <red tree>` runs
  over the touched clauses; a surviving mutant goes back to the session,
  and only a clean result is queued.

## Overlap with other changes

- `act-on-every-red-verdict-at-once` (approved, 4 of 7 tasks done,
  `coding-loop/FR-354`, `FR-355`): the stream, the classifier and the
  reactor this change extends for hotfix rows; its `load` rule stays as
  it is for every other gate.
- `start-a-repair-run-on-a-red-main` (approved, not built,
  `coding-loop/FR-918` to `FR-920`): a repair of a red head of `main` by a
  steward action after one regrade, "without changing an assertion". This
  change is the same shape for a hotfix's tree before or right after it
  lands; it reuses that change's key, attempt bound and steward route, and
  adds the oracle file rule and the mutation step, which a main repair can
  adopt later.
- `land-a-hotfix-through-the-land-queue-and-retire-the-train-bridge`
  (approved, `coding-loop/FR-1621`) and
  `gate-a-hotfix-on-its-precommit-and-alert-a-red-main` (draft,
  `deployment/FR-1683`, `FR-1684`): they produce the hotfix reds and the
  fix-forward item; this change acts on them and keeps the item.
- `rerun-an-overload-red-only-where-load-can-change-it` (approved,
  `testing/FR-1422`): inside one gate run, a test that failed alone is
  never rerun. This change agrees: a red with a test that failed alone is
  never requeued as overload.
- `eject-a-landings-culprit-by-its-failing-tests` (approved,
  `coding-loop/FR-1586`): finds which entry of a train broke it, by the
  same failed-alone tests; a hotfix is one entry, so no search is needed.
- `check-every-golden-a-generator-renders` (draft, `testing/FR-1640`):
  the only way a repair may change a golden file.
- `gate-a-hotfix-on-its-precommit-and-alert-a-red-main` (draft, its
  `deployment/FR-1932` folded in 2026-12-01) and `bound-a-gate-runs-connections-by-its-cluster`
  (approved, not built, `testing/FR-1525`, `deployment/FR-581`): they
  remove the two measured causes upstream (an unused test helper, the
  connection limit); this change handles what still gets through.

## Non-Goals

- Repairing a red of a lane, a train or `main`: those keep their rules
  (`coding-loop/FR-355`, `start-a-repair-run-on-a-red-main`).
- Deciding whether a hotfix should have landed; a repair never reverts.
- Changing the gate's own rerun of failed tests (`testing/FR-1302`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1973` to `coding-loop/FR-1975`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.VerdictClass` and
  `Lagrange.Loop.VerdictReact` (hotfix rows, `overload`, the repair key);
  the repair brief and its hand-back check.
- `gatehouse`: `mix gatehouse.mutate` is called with `--base`; no change.
- The land queue's hotfix check writes its verdict row to the host stream
  (`deployment/FR-359`) with gate `hotfix`, if it does not yet.

## Metric

Hotfix reds that waited for the orchestrator: 4 of 4 on 2026-11-30, and
2 of them overload. Target: an overload red is checked again with no
person and no agent, and a real red has a repair branch queued or two
sessions named within 30 minutes.
