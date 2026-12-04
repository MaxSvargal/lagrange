## Why

An agent in a lane runs `mix precommit` after each task, fixes, runs it
again, then commits each task; each commit starts the background gate of
`testing/FR-1033` on a new tree, and `mix gatehouse.lane.push` wants one
more green run on HEAD. The same steps run on the same inputs many times.

The catch ledger of this Mac shows it. From 2026-11-14 to 2026-11-17 the
`precommit` gate ran 537 times over 348 trees: 13401 step runs that ran a
check, 408 k step-seconds, or 113 step-hours in a span of 79 hours. `text`, `prompt_names`, `quarantine`, `dead_paths`, `task_ledger`,
`deps.unlock`, `readonly` and `shebang_mode` ran in all 537 runs;
`boundary.packages` ran 464 times at 87 s each. Under load 40 to 65 the
reruns also flake (`registries`, `pubsub_check`, `package_repeat` seat
waits), and each flake costs another full run.

Two reuse rules exist (`packages/gatehouse/lib/gatehouse/gates.ex:1193` and
`packages/gatehouse/lib/gatehouse/gates.ex:1328`) and both miss most of this:

- `testing/FR-1113` skips a run only when the whole tree hash holds a green
  verdict. A tick in `tasks.md` changes the tree, so every step runs again.
- `testing/FR-1186` keys a step's pass on the content of its `paths:`, but
  only for a step with `paths:` and no `scope:`. `format`,
  `boundary.packages`, `package_tests`, `gate_answers`, `test_put_env`,
  `compile` and every step without `paths:` (`text`, `readonly`,
  `prompt_names`, `deps.unlock`, `dead_paths`, `ash_codegen`, `sobelow`)
  have no key. Each keyed run also reads and hashes every matched file. A
  hit is not written to the catch ledger, so its rate cannot be read.

## What Changes

- **Every precommit step has an input key** (`testing/FR-1343`): its
  declared inputs (`paths:` globs, the `inputs` closure, the base for a step
  scoped by the diff) read as blob ids from the tree being judged, plus the
  step's build and the project's config. A step whose key holds a pass is
  reported `cached` and does not run, on any tree or branch of the
  checkout's common directory. A step that declares nothing is keyed on the
  whole tree, so it is never reused more widely than today. `compile` runs
  when any step that needs it runs. Each cached step writes a `cached` row
  to the catch ledger.
- **The commit is the gate** (`testing/FR-1344`, modifies
  `testing/FR-1033`): for an agent, runner or orchestrator actor, the
  `pre-commit` hook runs the precommit steps on the staged tree, through
  the step cache, records the verdict on that tree, and refuses the commit
  on a red one with each failed step and its first finding. The background
  gate starts nothing for a tree that holds a verdict, as now. `mix
  precommit` stays an optional dry run that fills the same cache and
  verdict, so a commit right after it costs only the key lookups.
- **Prepush and the hand-back reuse step passes** (`testing/FR-1345`):
  `mix prepush` and `mix gatehouse.handback` read the same keys for each
  step whose key is the same under their scope.
- **A lane commits once** (`coding-loop/FR-521`):
  `mix gatehouse.openspec.task_commit CHANGE --ticked` commits every task
  the staged `tasks.md` ticks that HEAD's does not, with one `Task:`
  trailer per task. A lane ticks tasks with their `Fault-injection:` and
  `Caught-by:` lines as it goes and commits once at its end; a mid-lane
  commit is a checkpoint before a risky step or a handover only.
- **Docs and skills follow**: the `lagrange-lane-protocol` skill, its
  `references/handback.md`, the orchestrator and reviewer references,
  `CLAUDE.md`, `docs/agents/gates.md` and `docs/agents/testing.md` stop
  asking for `mix precommit` after each task and before each commit, and
  ask for one commit per lane with a Bash timeout of 600000.
- **Before and after numbers**, MEASURED, in `docs/agents/measurements.md`:
  commit wall time for a code edit, for a `tasks.md` tick, and for a rerun
  with nothing changed.

## Non-Goals

- Changing what any step checks, or which steps a gate lists.
- Changing the loop's runner: it still commits each task
  (`coding-loop/FR-237`), and its commits reuse the cache like any other.
- Caching the test suites of `prepush` beyond the test pass store they
  already use (`Gatehouse.Tests.closure`).
- A person's commit: with no actor set the `pre-commit` hook formats as it
  does today and runs no gate step.
- Sharing the cache across machines.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1343` (an input key for every precommit
  step) and `testing/FR-1345` (prepush and hand-back reuse); modifies
  `testing/FR-1186` (its key reads blob ids of the judged tree, and a hit
  is reported `cached`).
- `gates`: modifies `testing/FR-1033` (the commit gate runs in the commit
  for an agent actor) and adds `testing/FR-1344` (the commit is the gate).
- `coding-loop`: adds `coding-loop/FR-521` (one task commit for every
  ticked task of a lane).

## Impact

- `gatehouse`: `Gatehouse.StepKey` keys every step from `git ls-tree` blob
  ids; `Gatehouse.Gates` runs a precommit against a given tree, reports
  `cached`, and gates `compile` on the steps that need it;
  `Gatehouse.Catches` writes `cached` rows; `priv/githooks/pre-commit`
  runs the gate for an actor.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.TaskCommit` takes `--ticked`;
  the plugin's `precommit.sh` keeps the red-verdict refusal and drops the
  guards the hook now runs; `gate-worker.sh` lends its shadow worktree to
  the hook; the lane protocol, orchestrator and reviewer skills.
- `ops`: `Ops.Gates` declares inputs on each step that lacks them.
- Depends on `skip-a-precommit-the-tree-already-passed` (`testing/FR-1113`,
  in progress): the tree verdict it records is the one the hook writes.
