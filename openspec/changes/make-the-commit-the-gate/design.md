## Context

Today a lane's tree passes through these runs:

| Run | Where | What it reuses |
|---|---|---|
| `mix precommit` after each task, often several times | `Gatehouse.Gates.run_gate(:precommit, ...)` | the whole-tree verdict (`testing/FR-1113`); `Gatehouse.StepKey` for steps with `paths:` and no `scope:` (`testing/FR-1186`) |
| PreToolUse `precommit.sh` on each `git commit` | `readonly` and `test_integrity` as two `mix gatehouse.step` boots | nothing |
| PostToolUse `background-gate.sh` then `gate-worker.sh` | `mix gatehouse.run precommit --json` in a shadow worktree | the tree verdict, the same keys |
| `mix gatehouse.lane.push` | reads the verdict on HEAD's tree | - |
| `mix prepush`, `mix gatehouse.handback` | `run_with_ledger/3` | `_build/prepush.passed` rows and the same keys |

A precommit is scoped by the lane's diff against the base, not by the
staged diff, so a `tasks.md` tick still reaches every step the lane's code
reaches. Only keyed steps can skip, and most heavy steps are not keyed:
`boundary.packages` (`scope:`), `text`, `prompt_names`, `quarantine`,
`dead_paths`, `task_ledger`, `deps.unlock`, `readonly`. A key hit is
reported as `:earlier`, which `Gatehouse.Catches` does not write, so the
ledger cannot show the hit rate.

## Goals / Non-Goals

**Goals:** one gate run per commit; no step reruns on unchanged inputs; a
commit after a dry run costs the key lookups only; numbers before and after.

**Non-Goals:** see the proposal. Nothing here loosens a gate: every
decision below can only turn a run into a `cached` report when the step's
declared inputs, build, config, actor and scope are byte-equal to a run that
passed.

## Reuse record

| Candidate | Reused how |
|---|---|
| `Gatehouse.StepKey` (`keys/3`, `recorded/2`, `record/3`, `drop/2`, `store/1`) | extended, not replaced: the key gains blob ids, scope, base and actor; the store and its directory stay |
| `Gatehouse.Gates.precommit_keys/3`, `run_with_ledger/3`, `key_miss/3` | the one lookup path for precommit, prepush and handback |
| `Gatehouse.Gates.tree_hash/1`, `record_tree_pass/2`, `Gatehouse.Verdicts` | the verdict the hook writes and `lane.push` reads |
| `gate-worker.sh` `checkout`/`relink` (shadow worktree with a copy-on-write `_build`) | moved to `gate-lib.sh` so the `pre-commit` hook and the worker share it |
| `gate-lib.sh` `verdict_stands`, `last_verdict` | the hook's "already judged" test |
| `Gatehouse.Tests.closure` and the test pass store | untouched; suites keep their own keys |
| `Gatehouse.Catches.record/4` | gains the `cached` row |
| `Gatehouse.OpenSpec.TaskCommit`, `Gatehouse.OpenSpec.TaskLedger`, `Gatehouse.OpenSpec.Lane` | `--ticked` reads ticks the way `TaskLedger` and `Lane` already do (staged `tasks.md` against HEAD) |
| `Gatehouse.Table` (`mix gates.check`) | holds the `actor: true` rule |

## Decisions

- **D1. Key from blob ids, not file reads.** The judged tree is a tree
  object: the staged tree in the hook, `tree_hash/1` in `mix precommit`, the
  checkout or merge tree in prepush and handback. One `git ls-tree -r -z
  <tree>` gives every path and blob id; each step's glob filters that list.
  This drops the per-file read and sha256 of `StepKey.digests/2`, and the
  key of a file is the same in every worktree that holds the same content.
  Alternative: keep content digests (rejected: it reads every matched file
  on every run and cannot name the staged copy of a partly staged file).
- **D2. Every step gets a key; "no `paths:`" means the whole tree.** That
  is the reuse `testing/FR-1113` already grants, per step instead of per
  run, so it is never wider than today. A step gains reuse only by
  declaring narrower `paths:`; the declaring is a follow-on task per step
  in `Ops.Gates` and `Gatehouse.Steps`, each with a key-miss oracle
  (`testing/FR-1187`). Alternative: refuse a step without `paths:`
  (rejected: it blocks every product's custom step on day one).
- **D3. Scope and base are in the key.** A step with `scope:` or `plan:`
  judges the diff from the base, so the base commit and the scope mode
  (`diff` or `all`) enter its key; its precommit pass is never a prepush
  pass (`testing/FR-1345/S2`). A step with only `paths:` reads its paths
  whole in both gates and shares one key.
- **D4. The actor is in the key only where it changes the verdict.** A step
  declares `actor: true`; `mix gates.check` fails on a step whose check
  module or run module calls `Gatehouse.Actor` without it (today
  `readonly`, `test_integrity`, `task_ledger`, `unreserved ids`, `status`).
  Alternative: always key on the actor (rejected: a lane's agent pass would
  never serve the orchestrator's prepush).
- **D5. `compile` is never cached, and is skipped when no step needs it.**
  A cached `compile` verdict says nothing about the `_build` on disk, and a
  step reading a stale build could pass wrongly. Incremental compile on an
  unchanged tree is a no-op; when every step that needs `compile` is
  `cached` or unaffected, it does not start at all, which is the
  `tasks.md` fast path (`testing/FR-1343/S1`).
- **D6. The gate runs in the `pre-commit` hook, for an actor only.** The
  hook has the exact index the commit uses, so it judges the commit's tree
  and nothing else. It runs `mix gatehouse.run precommit --tree <sha>`: in
  place when `tree_hash/1` of the checkout equals the staged tree, else in
  the shadow worktree of `gate-worker.sh` at that tree. `GIT_INDEX_FILE`,
  which git sets for the hook, is removed from the steps' environment so a
  step's own git calls read the checkout's index. A person (no actor) keeps
  today's format-only hook. Alternative: keep the background worker and
  make it fast (rejected: the agent then commits on top of an unjudged
  commit and learns of a red later, and `lane.push` waits for it).
- **D7. PreToolUse keeps the cheap refusals only.** For a command whose
  input has `agent_id`, `precommit.sh` keeps the unresolved-directory and
  red-verdict refusals and drops the two `mix gatehouse.step` boots: the
  hook runs `readonly` and `test_integrity` as steps with the actor. A
  session with no actor keeps all three (`testing/FR-1033/S3`).
- **D8. `cached` is a status, written to the ledger.** `:earlier` with a
  key becomes `:cached`; the catch ledger gets the row with 0 s and the
  key prefix in the detail, and the summary prints `cached <key12>`. The
  hit rate and the MEASURED numbers read from the ledger.
- **D9. A lane commits once.** The lane ticks each task with its two
  evidence lines as it finishes it and runs `mix gatehouse.step NAME` for
  the steps the task touches while iterating. At the end it stages
  everything, runs at most one `mix precommit` dry run if it wants the
  findings before the commit, then `task_commit CHANGE --ticked` once, with
  Bash timeout 600000. Per-task history comes from `tasks.md`
  (`Gatehouse.OpenSpec.Lane`, `TaskLedger`), never from commit count; no
  gate counts `Task:` trailers today (searched: `Task:` is written by
  `TaskCommit` and read by nothing). A mid-lane commit is allowed only as a
  checkpoint before a risky step or a handover, and costs the changed
  steps only.
- **D10. Enforcement.** The key rules are code in `Gatehouse.StepKey` and
  `Gatehouse.Gates`, held by the scenario tests; the actor rule is
  `mix gates.check`; the one-commit rule is the skill text plus
  `task_commit --ticked`, held by `lane_protocol` skill tests; the
  `cached` ledger row is checked by `testing/FR-1343/S5`.

## Measurements

Task 1.1 records the before numbers and task 5.3 the after numbers, both
MEASURED with the load average, in `docs/agents/measurements.md` under a new
"Commit gate" heading, on this repository at one tree:

| Case | Before | After |
|---|---|---|
| commit of a one-line edit in `packages/gatehouse/lib` (agent, hooks on) | task 1.1 | task 5.3 |
| commit of a `tasks.md` tick only | task 1.1 | task 5.3 |
| `mix precommit` again with nothing changed | task 1.1 | task 5.3 |

"Before" for a commit is the PreToolUse time plus the background gate run
until its verdict lands, since the lane waits for that verdict at
`lane.push`.

## Risks / Trade-offs

- **A commit now waits for its gate.** With one commit per lane and the
  cache, that is one run per lane instead of one per task plus the dry runs.
  The Bash call needs timeout 600000; the skill says so.
- **A glob that leaves out a file its step reads** reuses a stale pass.
  Today's key-miss rule (`testing/FR-1187`) catches it on the next `--all`
  run and drops the key; each new `paths:` declaration carries a
  fault-injection that edits a read file outside the glob.
- **The hook and git's lock.** Git holds `index.lock` while the hook runs.
  `tree_hash/1` writes through a copy of the index and the steps run with
  `GIT_INDEX_FILE` removed; a step that writes the index would fail, and no
  precommit step does (every step is a check, `docs/agents/gates.md`).
- **Shadow worktree cost.** A partly staged commit pays a checkout and a
  copy-on-write `_build` clone, as the worker does today.
- **Hit rate under the base moving.** Diff-scoped steps rekey when the base
  moves; that is correct and costs one run per base move.

## Open Questions

- Subject of a several-task commit: `N tasks: <first task's subject>`
  (recommended, fits 50 characters and names the work), or the change's
  name (shorter, says less). Assumed the first.
