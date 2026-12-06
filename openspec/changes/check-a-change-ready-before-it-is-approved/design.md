## Context

`Gatehouse.OpenSpec.Approve.approve/3` refuses on `Validity.change/3` and `Status.reason/2` and collects
`Ready.change/2` findings and `DependencyMet.unbacked/2` edges into its result without refusing. `mix openspec.check`
is `Mix.Tasks.Openspec.Check` in `ops/lib/mix/tasks/openspec.check.ex`; it runs `Ops.Gates.steps(:openspec_check)`
(`verification/FR-068`) within 30 seconds (`gates/FR-028`), skips a tree it already passed (`testing/FR-1172`), takes
only `--all`, and ignores the argv each step's `run` receives. Each step names its fix (`verification/FR-045`); `mix
fix` runs the command fixes of every gate.

The owner, 2026-12-06 (translated): "Why not one openspec.check?" A first draft of this change added `mix
openspec.ready`; this one adds no command.

## Decisions

- **D1. One rule module, two callers.** `Gatehouse.OpenSpec.Ready.check(root, changes)` returns the readiness
  findings of each named change: `Validity` for the change, the `Ids` and `UnreservedIds` findings on its ids,
  `Card.lint/2`, its own Mix-task and estimate read, and `DependencyMet.unbacked/2` for its edges. `Ops.Gates` runs
  it as the step `change ready`; `Approve` calls it. The package cannot call `Ops`, so the module lives in the
  package and the step wraps it. Nothing is re-implemented.
- **D2. Scope by name.** `mix openspec.check CHANGE...` passes the names to every step's `run`; the `change ready`
  step reads only them, and the run fails only on that step's errors. Every other step runs as before and a failure
  it reports is printed under `base:` and does not count, so one bad change elsewhere does not hold this one back.
  The content key of `testing/FR-1172` and `testing/FR-1290` takes the names, so a scoped pass never stands for a
  whole-tree pass.
- **D3. A whole-tree run warns.** With no change named, `change ready` reads every `draft` and reports its findings as
  a warning. The 60 drafts of the base do not turn the gate red; their authors see the findings.
- **D4. What is an error.** A validation fault, a colliding or unreserved id, a card fault, a Verify naming a Mix task
  the tree does not define, a missing estimate and an unbacked edge are errors. A wait on another change or an unmet
  `depends_on` is a note: it is scheduling, not quality.
- **D5. `--fix` runs the rules' own fixes.** Each finding carries its fix as data (`verification/FR-045`); `--fix`
  runs the command fixes of the named changes' findings, once, and then checks again: `mix
  gatehouse.openspec.renumber CHANGE` for a colliding id, `mix gatehouse.openspec.id_next --claim ID` for an
  unreserved one, and the edge drop of `mix gatehouse.openspec.status --fix` applied to the named change only. A fix
  that needs a choice (which task proves a scenario, which files a task writes) stays a finding; the card fill of
  `spec-process/FR-004` is the plan run's.
- **D6. Approval refuses, and names the repair.** The owner asked for the refusal. Against the user rule, the refusal
  costs a person one command: `approve.not_ready` names each error and `mix openspec.check --fix CHANGE`. There is no
  override flag.

## Risks / Trade-offs

- [Drafts with old-style tasks stall at approval] -> `--fix` and the plan fill of `spec-process/FR-004` add most
  fields; the rest is named per task.
- [A scoped run hides a base red] -> the `base:` lines are printed, and the whole-tree run in `pre-push` still fails
  on them.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206): RESHER holds 760 SCR files in open changes
and made 143 commits about SCRs or change requests in the 7 days before.

MEASURED 2026-12-06 by lane lgconveyor-1206 in this repository at `baca39ef6`: 852 open changes (750 approved, 42
in progress, 60 draft); 110 of them hold an `scr/` directory. Read at the same commit:
`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex` refuses on validity and status only and returns
`ready:` findings unrefused; `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.approve.ex` documents that
neither `ready:` nor `unbacked:` lines refuse.

READ 2026-12-06 by lane lgconveyor2-1206: `ops/lib/mix/tasks/openspec.check.ex` parses only `--all`;
`spec_check/3` in `ops/lib/gates.ex` builds each step with `run: fn _argv -> ...`.

## Forward review

### Related changes

- Builds on `write-each-task-as-a-card` (the card lint). Read by `rehearse-a-change-before-it-is-approved` and
  `draft-from-gaps-when-approved-work-runs-low`. Extends `verification/FR-068`, `verification/FR-045`,
  `verification/FR-1178` and `verification/FR-1294`; reuses `verification/FR-1382` and `verification/FR-1158`.

### Options

One-way door: approval refuses a change that is not ready and no flag overrides it; `mix openspec.check --fix CHANGE`
clears the mechanical findings in one command.

### Load and time budget

The `change ready` step reads the named changes, or the drafts, within the 5 s step budget of `gates/FR-028`.

### Complexity

O(changes read + their files).

### Resource bounds

One process; `--fix` writes only the named changes' files and the id reservations.

### Recursion and re-entry

`--fix` runs once, then checks; a second run finds nothing more to fix.

### Failure and degraded mode

A rule that cannot run (no `openspec` CLI) is an `error` naming the cause; approval stays refused, which is the safe
side for a person's spec.

### Security and tenancy

n/a: reads and writes the repository only.

### Public interface

`mix openspec.check [--all] [--fix] [CHANGE...]`; the refusal `approve.not_ready`. No new Mix task or alias.

### Observability

Each refusal appends a friction ledger row as the approve task's other refusals do (`verification/FR-1106`).

### Second and third step

The `pre-push` hook can name each pushed draft to `mix openspec.check`.
