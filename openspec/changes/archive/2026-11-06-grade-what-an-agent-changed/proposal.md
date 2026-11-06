## Why

A gate that an agent's diff passes can still be a gate the agent bent.
Four ways of bending it have been seen in unattended runs on products
that use OpenSpec, and `gatehouse` catches none of them today:

- **Weakened tests.** The diff removes more assertions than it adds, or
  rewrites an existing test while no source file changes. The test suite
  then passes because it checks less. `Gatehouse.SourceRules.TestHygiene`
  refuses bad lines a diff adds (`testing/FR-053`), but not lines it
  removes.
- **Edited read-only paths.** An agent edits the contract, the spec or the
  gate config that grades it. RESHER keeps its own check for this
  (`config/readonly_paths.txt`, `mix resher.lint.readonly`); each product
  writes it again.
- **A task list that moved under the gate.** A task is deleted, its text is
  changed, or its box is ticked without the evidence the product requires.
  `gatehouse_openspec` checks a change's `status:` and the requirement text
  (`Gatehouse.OpenSpec.ObligationLock`), but not `tasks.md` against the
  base commit.
- **Failures that were there before.** A step that already fails on the base
  commit fails the agent's diff too. The agent then spends its turn on a
  failure it did not cause, or learns that a red step can be ignored.

The bash loop `pawl` holds all four as grading logic
(`lib/integrity.sh`, `lib/scope.sh`, `lib/worktree.sh` in that repository).
Its owner asked on 2026-11-04 that the loop be rewritten for products on
Lagrange; these checks are its first part, and they are worth having in an
attended session too.

## What Changes

- **Test integrity.** A new `Gatehouse.SourceRules.TestIntegrity` rule
  compares the diff against the base ref. It refuses a diff whose test files
  lose more assertion lines than they gain, and a diff that changes an
  existing test file while no file under `lib/` changes (`tests: [sources:]`
  also holds test helpers, so it cannot be the measure).
  The assertion pattern is a setting; the default is the ExUnit family.
- **Read-only paths.** A new `:readonly` gate step reads `readonly:` globs from
  `.gatehouse.exs`. A diff that touches one is refused when the actor is an
  agent and reported otherwise. The actor is `GATEHOUSE_ACTOR`, which the
  plugin's hooks and a loop set to `agent`.
- **Task list against the base.** A new `Gatehouse.OpenSpec.TaskLedger`
  check refuses, for an agent actor, a change whose `tasks.md` lost a task
  or changed a task's text since the base ref, and a task ticked without the
  lines `openspec: [tick_requires: [...]]` names.
- **One configurable base.** These checks compare against one base ref:
  `mix gatehouse.run --base REF` when given, else the `base:` setting in
  `.gatehouse.exs`, else `main`. A product whose people merge into
  another branch (`develop`, say) sets `base:` once; `.gatehouse.exs` is
  evaluated, so `System.get_env/2` there reads a product's own variable.
  On the base branch itself the comparisons do not run: their steps end
  `skipped`.
- **Results a loop can read.** `mix gatehouse.run GATE --json` prints each
  step's result as a JSON line with its findings and the step's fix.
- **One definition of the actor.** `GATEHOUSE_ACTOR` is `agent`, `runner`
  or unset for a person, defined here once.
- `mix gatehouse.install` writes `readonly:` with the gate config itself
  (`.gatehouse.exs`), and the step joins `precommit`.

## Non-Goals

- Detecting scope creep. What counts as surface nothing asked for is the
  product's oracle; a loop asks it (`run-a-change-through-a-coding-loop`).
- Stopping a person. Every refusal here is for an agent actor; a person's
  commit gets the same findings as reports.
- Replacing `mix gatehouse.quarantine`: a skip tag a diff adds is already
  refused there.
- Moving `mix gatehouse.mutate`, `gatehouse.quarantine` and the test
  repeat onto the `base:` setting. They keep their own `--base` default;
  a later change may point them at it.
- Grading a failure already on the base as `at base`. The owner's
  simplification review (2026-11-05) deferred it (design, Deferred).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1002` (weakened tests),
  `verification/FR-1003` (read-only paths), `verification/FR-1004` (the
  task list against the base) and `verification/FR-1005` (`--base` and
  `--json` on `mix gatehouse.run`).

## Impact

- `packages/gatehouse`: the `base:` setting and its resolver,
  `source_rules/test_integrity.ex`, a `:readonly` step, `--base` and
  `--json` on `mix gatehouse.run`, `gatehouse.install`.
- `packages/gatehouse_openspec`: `open_spec/task_ledger.ex`, the
  `tick_requires:` setting.
- `priv/claude_plugin/scripts/precommit.sh`: exports `GATEHOUSE_ACTOR=agent`.

## Consumers

- RESHER: `readonly:` takes the globs of `config/readonly_paths.txt`,
  `tick_requires:` takes `Fault-injection:` and `Caught-by:`, and `base:`
  is `System.get_env("RESHER_BASE_REF", "develop")`. Its
  `mix resher.lint.readonly` becomes a thin call (its change 151, task 7.2).
  Cost: two settings. Escape hatch: leave `readonly:` and `tick_requires:`
  unset.
- axonn: keeps `protected_regions.ex` for regions inside a file; gets
  `readonly:` for whole files. Cost: none until it sets `readonly:`.
- Reelsberry. Cost: the test integrity rule may refuse an agent's
  legitimate test rewrite; a person commits it. Escape hatch: remove the
  rule from `source_rules: [modules: ...]`.
