> Superseded 2026-11-18 by `rebuild-the-gates-on-one-check-kernel`: task 3.1 (`step_inputs.tsv`) becomes check metadata in the kernel. Ticked work stands; the change now depends on `rebuild-the-gates-on-one-check-kernel`.

## Why

After `make-the-commit-the-gate` a commit that ticks one line of
`tasks.md` still costs 73 to 228 s (MEASURED 2026-11-17,
`docs/agents/measurements.md`, "Commit gate", on `lane/commit-is-the-gate`).
The step cache of that change keys a step on its `paths:` and keys a step
without them on the whole tree, and eight steps declare no `paths:`: `text`,
`prompt_names`, `task_ledger`, `quarantine`, `gate_answers`,
`boundary.packages` (`ops/lib/gates.ex:676`), `sobelow` and `dead_paths`. The catch ledger shows the
cost: from 2026-11-14 to 2026-11-17 `precommit` ran 537 times and those steps
ran in all 537; `boundary.packages` ran 464 times at 87 s, 11.2 hours of one
step that no tick can change the result of.

Two steps of the gate also fail without a defect in the tree, and each
failure costs a full rerun: `pubsub_check` exits on a 5000 ms
`:application_controller` call from `packages/lagrange_resource/lib/mix/tasks/pubsub.check.ex:26` (5 failures in 1552 runs of the ledger since
2026-10-28, all on 2026-11-17 between 06:39 and 10:11 UTC), and `registries`
peaks at 34 to 188 MB against its 17 MB baseline between identical runs
(reported 2026-11-17; the "Commit gate" table holds one red of it).

## What Changes

- **A step declares what its key reads (`gates/FR-030`).** `Gatehouse.Step`
  gains `reads:` (globs whose files enter the key by content, and globs whose
  files enter it by path only) for a step that is scoped by the diff, where
  `paths:` would replace its planner, and `tree:` (a reason) for a step whose
  real input is the whole tree. Neither changes which diffs reach a step or
  what it runs; both only narrow the key of `testing/FR-1343`.
- **The eight steps declare their inputs (`gates/FR-031`).** Seven get
  `paths:` or `reads:`; `text` says `tree:` with its reason, since it judges
  every text file. A tick in `tasks.md` then runs `task_ledger` and `text`
  and none of the code-only steps.
- **A step with no declaration fails `mix gates.check` (`gates/FR-032`)** unless
  the project's baseline of undeclared steps names it, which holds the steps
  this change does not declare and only shrinks.
- **`pubsub_check` survives a slow `:application_controller` (`gates/FR-033`).**
  A step that exits on a timed-out call to `:application_controller` runs
  once more, as a build race already does (`testing/FR-1230`).
- **`registries` reads a warm cache in a cloned build (`gates/FR-034`).** Its
  per-file facts are a function of the file's bytes, so they are stored
  portable and a worktree that clones a warm `_build` parses nothing.
- **Before and after numbers**, MEASURED, in `docs/agents/measurements.md`:
  the "Commit gate" tick case, `registries` cold and warm, and the
  `pubsub_check` failure count over a day.

## Non-Goals

- Declaring the inputs of every other step. The steps outside the eight stay
  whole-tree and are listed in the baseline of `gates/FR-032`; each leaves it
  when a later change declares it.
- Changing what any step checks, or which steps a gate lists.
- Finer reuse inside a step, per project or per package (`testing/FR-1125` of
  `spend-the-prepush-on-what-changed`); a step-level key and a project-level
  skip compose.
- Moving `pubsub_check` or `registries` to a subprocess
  (`run-the-read-only-gate-steps-beside-the-writers` keeps them in the VM).
- Raising the memory bound of `registries` (`verification/FR-905`) or the
  5000 ms timeout of `:application_controller`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `gates/FR-030` to `gates/FR-034`. They extend
  `testing/FR-1343` and `testing/FR-1186` (of the unlanded
  `make-the-commit-the-gate`) and `testing/FR-1230`; none modifies them.

## Impact

- `gatehouse`: `Gatehouse.Step` (two fields), `Gatehouse.StepKey` (reads the
  new fields), `Gatehouse.Table` (the `mix gates.check` rule),
  `Gatehouse.Gates` (the one rerun of `raced/2`), `Gatehouse.SourceCache`
  and `Gatehouse.Registries.Source` (a portable scan).
- `ops`: `Ops.Gates` declares inputs on seven steps and `tree:` on one;
  `ops/baselines/step_inputs.tsv` is new.
- `.gatehouse.exs`: a `step_inputs: [baseline:]` section.
- Depends on `make-the-commit-the-gate` (`testing/FR-1343` and its
  `Gatehouse.StepKey`, task 2.1): this change declares, per step, what that
  one leaves to a follow-on in its design D2.
