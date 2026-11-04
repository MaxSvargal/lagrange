## Context

`gatehouse` already reads a diff against a base ref (`Gatehouse.ChangedFiles`,
`TestHygiene`'s added lines), runs steps by name with findings as JSON
(`mix gatehouse.step --format json`) and keeps a catch ledger every
worktree shares (`Gatehouse.Catches`). `gatehouse_openspec` already reads a
change's tree and its tasks (`Status`, `PendingGraders`). The checks
here are diff comparisons over those readers; none needs a new reader.

The rules come from `pawl`, where they ran in bash against `git diff`:
`agent_gamed_tests` (`lib/integrity.sh:81-279`), `agent_touched_frozen`
(`lib/scope.sh:59-65`), the task marker baseline
(`lib/integrity.sh:297-313`, `lib/converge.sh:149-156`) and `pawl_baseline`
(`lib/worktree.sh:103-133`).

## Decisions

- **Refuse an agent, report a person.** Each check asks who is committing.
  `GATEHOUSE_ACTOR=agent` comes from the plugin's `precommit.sh` and from a
  loop's runner; anything else is a person. A person edits contracts, task
  lists and read-only paths by design, so blocking them would push the
  check off. Alternative: block everyone and add a bypass flag. A flag an
  agent can type is no control, so it is rejected.
- **Count assertion lines, not assertions.** A line matching the pattern
  counts once. This is what `pawl` counted and it misses an assertion folded
  into a helper. Parsing the AST would catch more and tie the rule to one
  test framework, so it is left for a later change.
- **A rewritten test needs a source change beside it.** A diff that changes
  an existing test file and no file under `lib/` is refused. A diff that adds a
  new test file is never refused by this clause.
- **The task ledger reads the base ref, not a snapshot.** The base is the
  same ref every other diff rule reads, so a loop and a session agree.
- **One base ref, set once.** `mix gatehouse.run --base REF`, then
  `base:` in `.gatehouse.exs`, then `main`. `.gatehouse.exs` is evaluated
  (`gatehouse/lib/gatehouse/config.ex:65`), so a product that names its
  base in its own variable reads it there with `System.get_env/2`; a
  `GATEHOUSE_BASE_REF` layer would be a second way to say the same thing.
  The flag is for a caller that knows its base, such as a loop's run.
  Alternative: a flag per task. Three checks reading three flags would
  disagree on the base, which is the failure the `pawl` baseline guarded
  against, so it is rejected.
- **`--json` lives here.** The loop's run reads each step's result from
  `mix gatehouse.run GATE --base BASE --json`
  (`run-a-change-through-a-coding-loop`, `coding-loop/FR-003`); the gate
  runner is this draft's, so the flag is too. Each line comes from
  `Gates.run/2`'s `on_result:`.
- **The base branch itself is skipped.** When the current branch is the
  base, a diff against the base is only what is staged, and the person or
  loop on it is the one merging; the read-only, task-ledger and
  test-integrity steps end `skipped` with that reason. A detached HEAD
  equal to the base is the same case.
- **`tick_requires:` is one list.** Assumption: a product requires the same
  evidence for every ticked task with behaviour; a per-level list waits for
  a product that needs it.
## Reuse record

- `Gatehouse.ChangedFiles` and the added-lines reader in
  `Gatehouse.SourceRules.TestHygiene`.
- `Gates.run/2`'s `on_result:` for `--json`.
- `Gatehouse.OpenSpec.Tree` and the task parser in `Gatehouse.OpenSpec.Status`.

## Risks / Trade-offs

- **A refactor that moves assertions into helpers** is refused for an agent.
  The finding names the counts; a person commits it, or the agent adds the
  helper's assertions back in place.

## Enforcement

`TestIntegrity` is a `Gatehouse.SourceRules` module, the `:readonly` step
and `TaskLedger` are gate steps that `precommit` runs, and the actor comes
from the environment the plugin's `precommit.sh` and a loop's runner set,
so an agent cannot reach a commit without them. The base resolver is one
function every one of the three checks calls. A test per scenario drives
the step over a temporary repository with a base branch.

## Deferred

By the owner's simplification review (2026-11-05):

- **A failure already on the base does not block** (the first text of
  `verification/FR-1005`, whose id now holds `--base` and `--json`: the
  failing steps rerun on the base in a scratch worktree, findings cached
  per commit, `at base` findings pass).
  A loop's start already refuses a red base before any coder turn
  (`coding-loop/FR-021` in `run-a-change-through-a-coding-loop`), so a
  coder never starts on one. Build it when a product's base is green at
  the start and still shows failures an agent did not cause; it would
  take `spend-fewer-heavy-runs`' `fails alone` verdict
  (`testing/FR-1006`) and `make-the-gates-agree`'s per-commit key
  (`testing/FR-940`).
- **The `GATEHOUSE_BASE_REF` override.** `.gatehouse.exs` is evaluated, so
  `base:` reads any variable a product names; `--base` covers a caller.

## Open Questions

None.
