## Why

The owner asked on 2026-11-24: "fix all loop bugs and stabilize it, take the proposals that stabilize it". The orchestrator saw loop task commits refused by the repository's commit hook. Both refusals that could be read on 2026-11-24 were parked as a person's question that no person needed to answer:

- One was not the hook at all. `git commit` failed with `fatal: Unable to create '/home/dev1/loops/resher/.git/worktrees/4/index.lock': File exists`, a lock another git process held. The run was parked with "the repository's hook refused the task commit" and "Answer `subject: TEXT` to commit it".
- One was the hook's precommit, run again at commit time on the tree the runner was committing, ending red as an overload red ("failed at load 68.95 over ceiling 24 ... rerunning it once", then `** (Mix) precommit: 1 failed, 0 skipped: precommit`). It was parked with the same person ask.

The cause is one branch of the runner on main 526adf831. `commit_or_park/4` parks every `{:error, reason}` of the commit through `refused/5` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2427-2429`), whose ask always reads "the repository's hook refused the KIND commit of TASK ... Answer `subject: TEXT` to commit it with that subject, or say what to change and the coder resumes" (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2451-2454`). `refusal/1` keeps only the text (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2473-2475`). Nothing reads the output as `Lagrange.Loop.Gate.parse/2` reads a check (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:434`), so a git lock, a machine red and a named step red all become the same person question, and the run waits on a person until someone answers.

A second gap shows in the same refusal: the hook judged tree `dbdce7b26edc`, and no runner check log exists for that tree under `/home/dev1/loops/_loop/gates`, which holds every loop check log of the host. The runner ticks the task after its check passed (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2383`) and `TaskCommit` may drop files from the commit (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:238`), so the committed tree can differ from the checked one, and the hook's reuse of a green verdict for the same tree (`testing/FR-1113`, `skip-a-precommit-the-tree-already-passed`) cannot apply. Nothing records which tree was checked and which was committed, so how often this happens is not known.

### Open changes matched

- `skip-a-precommit-the-tree-already-passed` (main, in-progress, 3 of 4 tasks ticked, `testing/FR-1113`): the hook reuses a green verdict of the same tree. It is in RESHER's Lagrange pin 6c7f0bad2 (commit de94aa20b of 2026-11-08 is an ancestor). This change does not alter it; it records the trees so a mismatch is seen.
- `prune-and-rebuild-stale-loop-slots` (main, approved, `coding-loop/FR-745`): a hook refusal that names a stale build rebuilds the slot once. Kept: this change sends that cause to FR-745 before any other reading.
- `retry-a-run-parked-on-a-machine-fault` (main, approved, `coding-loop/FR-796` and its siblings): retries a run parked on a machine fault. A hook red read as a machine fault here parks the same way, so that retry applies.
- `make-the-commit-the-gate` (main, approved, all ticked) and `steady-the-commit-and-push-gates` (main, in-progress): the hook itself; they do not change how the runner reads a refusal.
- `guard-an-agents-writes-from-the-readonly-setting` (main, approved): lets an agent remove a stale `index.lock`; it is the agent's guard, not the runner's commit.

## What Changes

- **`coding-loop/FR-826`: a refused runner commit is judged by its cause.** The runner reads the failed commit's output: a held `index.lock` is a git lock, retried once after 30 s and then parked as the machine fault `git_lock` naming the lock file; otherwise the output goes through `Gate.parse/2`, and an `environment` kind parks as the machine fault of that kind, named agent steps resume the coder with the findings as a red check does, and only an output that names no step (a `commit-msg` refusal, an unknown refusal) keeps the person ask of `coding-loop/FR-606`.
- **`coding-loop/FR-827`: the commit records the tree it checked.** The `closed` event and a refused commit's `verdict` event carry `checked_tree`, the tree the passing check ran on, and `commit_tree`, the tree the runner committed or tried to; when they differ, the event lists the paths that differ.

## Non-Goals

- Making the hook reuse a verdict across a ticked `tasks.md` line: first measure with FR-827 how often and why the trees differ.
- Judging an overload rerun red as a machine fault inside Gatehouse (`packages/gatehouse/lib/gatehouse/gates/overload.ex`); a hook output that Gatehouse marks `environment` is honoured here.
- Removing a stale `index.lock`: the runner waits and then parks; a person or the agent guard removes it.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-826` and `coding-loop/FR-827`, the reading of a refused runner commit and the trees a commit records.

## Impact

- App: lagrange_loop.
- Code: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`commit_or_park/4`, `refused/5`, `close/6`, `closed/7`).
- Tests: new `packages/lagrange_loop/test/lagrange/loop/commit_refusal_cause_test.exs`; `commit_refused_test.exs` keeps its person-ask cases, which name no step.
- Operator: fewer person questions; a machine park instead of "the hook refused" for a held lock or a machine red.

## Consumers

- None in code: the change is inside the loop runner. Every product loop gets it with the next Lagrange pin.
