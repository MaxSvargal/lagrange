## Context

See proposal.md, Why. `Gatehouse.OpenSpec.Roadmap.graph/2` maps each open change to its open dependencies, resolving a dependency to met only through `ArchiveIndex.changes/1`; `waves/1` derives the waves from that map, so a change's wave plus one is its depth. `Lagrange.Loop.Watch.read/2` copies `open_dependencies` into each row's `open`, `decide/2` splits the approved rows on `open == []`, sorts them with `order/1` (`priority:`, then id) and holds a row with no `priority:` under `unprioritized/2`. `Gatehouse.OpenSpec.Ready.depends/2` reports each open dependency as not archived, and `waits/3` reports a task that waits for a change whose directory is under `openspec/changes/`.

`coding-loop/FR-015` and `coding-loop/FR-016` in the approved, unarchived `start-a-loop-when-a-change-is-approved` state the start rule with "archived" and the order as `priority:` then id; `coding-loop/FR-233`, modified by the approved `keep-the-inbox-to-decisions`, holds a change "whose metadata sets no `priority:`". This draft does not modify those three texts, since each has an open delta of another change; `coding-loop/FR-492` and `verification/FR-1293` narrow them, and Open questions says how their texts follow.

## Goals / Non-Goals

Goals: fewer changes waiting behind a dependency the work they cite no longer needs; blockers worked first; the figures reproducible and ratcheted. Non-Goals: see proposal.md.

## Decisions

### D1. Met is archived, finished, or every cited anchor landed

A dependency is met by any of three facts the tree holds without compiling: it is archived; every task of it is ticked on the base; or the dependent cites at least one of its anchors and each cited anchor has landed. The second alone frees 4 of the 148 waiting changes, the third 34 (Evidence). *Alternatives:* (a) "every task ticked" only: safe and simple, but leaves 30 changes waiting on work they do not use. (b) Read the dependency's code on the base (a test passing, a function defined): needs a compile per tick, and `verification/FR-1178` reads without one. (c) Count a dependency met when nothing is cited: rejected, a change that cites nothing may still build on everything (D7, the same reason).

A cited requirement id has landed when at least one task of the dependency names it and each one that does is ticked. A requirement id no task names never lands by citation; the dependency then has to finish. The base defines a cited module when `ScenarioLinks.definitions/3`, as `SpecRefs` already reads it, holds it.

### D2. Anchors and citations reuse the readers that exist

An anchor of D is a heading id of D's delta (`### Requirement:` under ADDED or MODIFIED) or a `module:` of its contract's `resources:`. C cites one when its proposal, design, tasks or delta names it, as `SpecRefs.refs/2` reads backticked refs from any text and `Tasks.parse/1` reads the tasks; an id matches as a whole id, so `FR-90` is not cited by `FR-900`, and a scenario id `cap/FR-N/S2` cites `cap/FR-N`. `verification/FR-1022` (`infer-dependencies-from-contracts`) uses the same module reading, so an edge it adds is backed by construction.

### D3. The graph keeps open and unmet apart

`Roadmap.graph/2` keeps `open` (the open dependencies) and adds `unmet` (the open dependencies not met by D1), each with the reason: the cited anchors not landed and the open task naming each, or "has not landed". `waves/1`, the state, `Ready.depends/2` and `Watch.read/2` read `unmet`; the dependency-cycle and dangling findings of `verification/FR-1012` keep reading `open`, so a cycle is reported whether or not its edges are met. `Ready.waits/3` reads "lands" as D1's second fact: the named change has no open task, or is archived.

### D4. Archive order stays with the archive step

Starting C on a met D does not change when C may be archived: `openspec archive` of a delta that modifies a requirement the main spec lacks fails, and `mix gatehouse.openspec.archive_ready` (rule 3 of `ops/scripts/archive-ready.sh`) archives a change only after its dependencies, among those it archives, are ready or archived. `verification/FR-1293/S5` guards that rule against the new met reading: the archive step keeps reading archived, not met. The watch's archive run of `coding-loop/FR-441` uses the same step.

### D5. The order counts waiting work and inherits priority

`order/1` becomes `{priority, -waiting, id}`. `waiting` is the number of open changes that reach the row through `unmet` edges, computed once per tick on the reversed graph. The priority read is the lowest of the row's own and every such waiting change's `priority:`; `unprioritized/2` reads it too, so a person's priority on X starts X's blockers under the hold. *Alternative:* the watch writes the inherited `priority:` into each blocker's metadata with `Lagrange.Loop.Priority.set/4`. Rejected: a commit to the base for every blocker each time a priority moves, values that go stale when the dependent's priority is removed, and a second writer of a key the person and the orchestrator own (`Lagrange.Loop.PlanCheck`). *Alternative:* order by the length of the chain behind a change instead of the count. Rejected: a change with one long tail of single dependents would outrank one that 17 changes wait on directly; the count is what idles lanes.

### D6. Unbacked edges warn and are dropped by `--fix`

An edge is backed when the dependent cites an anchor of the dependency (D2) or names the dependency in its proposal, where a person writes why one change comes after another. An unbacked edge is a warning in `Gatehouse.OpenSpec.Status`, never an error: the user rule forbids refusing a person over it, and `infer-dependencies-from-contracts` keeps "removing a dependency the artifacts do not imply" out of scope for the same reason. `--fix` drops it with `Metadata.put/3`, which leaves every other line as it was. `Status.fix/2` runs the inference of `verification/FR-1022` (when it has landed) before the drop, so one `--fix` reaches a fixed point: an inferred edge is backed by its module.

### D7. Two levers cut

- **Archive on landing.** Specified by `coding-loop/FR-441` (watch) and `review-and-land-a-finished-change` (runner). Under D1 a finished change holds no start, so the backlog of 16 costs only spec freshness, which those changes and the ceiling of `verification/FR-1151` already cover.
- **Task-level readiness across changes.** 909 of 1,033 open tasks of waiting changes name no requirement id and no change id of an open dependency (Evidence), so citation cannot tell a task that needs nothing from a task that never says what it needs. A change whose later tasks still wait cannot land as a whole change (`review-and-land-a-finished-change`), so a partial start holds a slot and a worktree on a branch that drifts. `run-a-task-after-the-tasks-it-builds-on` runs a change's tasks in order by default (`coding-loop/FR-465`), so the next open task is the only frontier anyway. With 115 approved changes startable on 2026-11-16, starts are not short; the order of D5 is what moves the chains.

### D8. The figures come from the roadmap, and two scalar ceilings ratchet them

`--chains` is a flag of `mix gatehouse.openspec.roadmap`, built from the same `build/2`: the histogram is the waves shifted by one, the longest chain is the deepest wave walked back through `unmet`, and the waiting counts are D5's. `--rule archived` builds the graph with D1's first fact only, which reproduces the 2026-11-16 figures. The two ceilings are scalar `*.ceiling` files under `ops/baselines/`, so `Gatehouse.Bookkeeping` already merges them to the lower value and refuses an unrecorded raise. The diff check reports only a diff that raises a figure, naming the edges it adds; it is an error only under `GATEHOUSE_ACTOR=agent`, as `verification/FR-1022` is, so a person's approval never fails over it. The finished-not-archived count gets no ceiling here: `verification/FR-1151` keeps one for the backlog.

## Reuse record

- `Gatehouse.OpenSpec.Roadmap` (`build/2`, `graph/2`, `waves/1`): extended with `unmet`, waiting counts and `--chains`; no new graph module.
- `Gatehouse.OpenSpec.Ready` (`depends/2`, `waits/3`): reads `unmet`; message text changes.
- `Gatehouse.OpenSpec.SpecRefs.refs/2` and `ScenarioLinks.definitions/3`: citation and "the tree defines the module", as `infer-dependencies-from-contracts` plans to use them.
- `Gatehouse.OpenSpec.Tasks.parse/1`: ticked and open tasks of the dependency.
- `Gatehouse.OpenSpec.Contract.parse/1`: the dependency's `resources:` modules.
- `Gatehouse.OpenSpec.Metadata.put/3`: `--fix` edits one key.
- `Gatehouse.OpenSpec.Status` (`findings/1`, `fix/2`): the warning and the fix, beside the `verification/FR-1012` findings.
- `Gatehouse.Bookkeeping` scalar ceilings: the two ceiling files; no new ratchet code.
- `Lagrange.Loop.Watch` (`read/2`, `decide/2`, `order/1`, `unprioritized/2`, `dependency_reason/3`): changed in place.
- `Lagrange.Loop.Status.health_metrics/3` and `mix lagrange.loop metrics`: one block added.
- `Lagrange.Loop.Inbox` orchestrator items (`coding-loop/FR-421`): the ceiling item.
- `mix gatehouse.openspec.archive_ready` and `ops/scripts/archive-ready.sh`: unchanged; their order rule is guarded by `verification/FR-1293/S5`.
- `Lagrange.Loop.Priority.set/4`: considered for writing inherited priorities and rejected (D5).
- `mix gatehouse.metrics` backlog block of `verification/FR-1153`: not reused, since it has not landed; when it does it can read `--chains --json`.

## Evidence

MEASURED 2026-11-16 at `server/main` `5169f4fe9` with a throwaway Elixir script over `openspec/changes/*/.openspec.yaml`, `tasks.md`, the deltas and `openspec/changes/archive/INDEX.tsv` (task 1.1 replaces it with `--chains`):

- Open changes: 293 (249 approved, 38 in-progress, 6 draft). Waiting on an open dependency: 148.
- Depth histogram (a change with no open dependency at depth 1): 1:145 2:44 3:20 4:8 5:8 6:6 7:4 8:5 9:9 10:10 11:7 12:4 13:6 14:5 15:5 16:4 17:2 18:1. The longest chain runs from `spend-the-prepush-on-what-changed` to `read-a-products-openspec-dialect`, 18 links.
- Every task ticked, not archived: 16.
- Most waited on (direct, transitive, ticked of total tasks): `drive-a-loop-from-a-chat-within-limits` 17, 75, 1/11; `review-and-land-a-finished-change` 11, 74, 1/10; `give-each-loop-role-a-versioned-skill` 11, 57, 7/12; `run-the-loop-the-same-on-every-host` 10, 49, 8/10; `start-a-loop-when-a-change-is-approved` 10, 66, 11/20.
- Approved and startable: 115; the two with the most waiting behind them are `drive-a-loop-from-a-chat-within-limits` (75) and `keep-one-copy-of-the-tooling` (69). 93 startable changes have no `priority:`.
- Prioritized changes: 29; 7 of them wait, 5 behind a transitive dependency with no `priority:`.
- Edges between open changes: 335; 231 cite a requirement id of the dependency; 104 do not, 74 of those name the dependency's id somewhere in the dependent's artifacts and 51 in its proposal; 53 are neither cited nor named in the proposal. 29 waiting changes wait only on unbacked edges.
- Read by D1's second fact alone, 4 waiting changes are freed; by D1 whole, 34; by D1 with the 53 unbacked edges dropped, 47, leaving 101 waiting and a longest chain of 16.
- Of the 144 changes D1's second fact leaves waiting, the next open task of 115 names neither a requirement id nor the id of a dependency that has not finished, and 909 of their 1,033 open tasks name neither (D7).

## Risks / Trade-offs

- [A dependent uses a dependency's work it does not cite, and starts too early] -> an uncited dependency is met only when it has finished (D1); a task that then lacks the code parks with the cause `dependency` of `coding-loop/FR-442`, which takes no place in the breaker window.
- [A dependency's task names a requirement id but the code for it lands in a later task that does not] -> the dependent's first turn finds it missing and parks as above; the author's fix is to name the id in the later task. The count of such parks is visible in `metrics` and can be checked a week after landing.
- [The order starves a change nothing waits on] -> priority still comes first, and a change with nothing waiting on it is ordered by id as today among its equals.
- [An inherited priority surprises a person reading `status`] -> `status` and the brief print where it came from (`coding-loop/FR-492`).
- [A dropped edge was a person's unstated order] -> only edges whose proposal does not name the dependency are dropped, the drop is one commit listing every edge (task 3.2), and an edge is restored by one line.
- [The ceiling check slows an agent's draft] -> it fires only on a diff that raises a figure, and the remedy is citing what the edge needs or a ceiling row naming the change.

## Open Questions

- The texts of `coding-loop/FR-015` and `coding-loop/FR-016` (`start-a-loop-when-a-change-is-approved`) and of `coding-loop/FR-233` (`keep-the-inbox-to-decisions`) still say "archived", "`priority:` then id" and "metadata sets no `priority:`". Recommended: at approval of this draft, the orchestrator files one spec change request against each of those two changes, replacing the words with references to `verification/FR-1293` and `coding-loop/FR-492`. Alternative: depend on both changes and modify the requirements after they archive; rejected, it would put this change behind `start-a-loop-when-a-change-is-approved`, which 66 changes already wait on.
