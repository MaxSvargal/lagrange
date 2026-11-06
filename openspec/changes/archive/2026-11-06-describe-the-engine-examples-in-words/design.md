## Context

`verification/FR-073` says a living spec names only what exists: each
backticked name in `openspec/specs/**` that looks like a module, a path or
a function must resolve, or sit in `ops/baselines/spec_refs.baseline`. The
baseline's own header calls its first block "illustrative: fixtures and
examples in scenarios". Two scenarios that `split-the-flow-runtime-from-
agent-words` adds name fixtures that way: `Shop.ReferenceCapture` in
`engine/FR-562/S1` and `Shop.MonthClose` in `engine/FR-557/S1`
(`Shop.Period` sits inside a longer span and is not read as a name). After
that change archives, `mix openspec.check` reports both names.

## Goals / Non-Goals

**Goals:** the two scenarios read the same and pass the check with no
baseline row; the framework spec names no product module.

**Non-Goals:** editing a test, or touching the other illustrative rows.

## Decisions

### D1. The wording changes, not the baseline

A baseline row says "this backticked name is on purpose". The name is not
needed: a scenario that says "a month-close flow" proves the same thing as
one that names a module the framework does not ship, and the framework
carries no product name (`platform/FR-057`). The baseline is for a name a
reader may want to look up.

The two `GIVEN` lines become:

- `engine/FR-562/S1`: "a flow module whose name ends in ReferenceCapture,
  with one step whose `run` is a module and no `pipeline_name`,
  `conversation` or `capacity`". The pipeline `:reference_capture` in the
  `THEN` line stays, because it is what the underscored last segment of
  that name gives.
- `engine/FR-557/S1`: "a run of a month-close flow admitted with the
  subject of one period record", and the `WHEN` line reads
  "`Flow.runs_for/2` reads that subject with a scope that can read it".

### D2. A MODIFIED delta, applied after the change it edits

`engine/FR-557` and `engine/FR-562` are added by
`split-the-flow-runtime-from-agent-words`, so this change `depends_on` it
and archives after it. The CLI refuses a MODIFIED block that lacks a
scenario title the living requirement holds, so each block repeats every
scenario, the unchanged ones verbatim. A MODIFIED block also replaces the
requirement body, so each body is the living one word for word:
`engine/FR-562`'s as SCR-001 of `keep-the-package-suites-honest` narrowed
it to flows declared with steps.

### D3. The tests keep their fixtures

`process_defaults_test.exs` and `run_subject_test.exs` build their flows
from the `Shop.*` modules they define. The check reads `openspec/specs/**`
and `ops/baselines/`; a test file is never read by it. A test that is
edited while no `lib/` file changes is held by `testing/FR-1002` anyway, so
leaving them is also the cheaper path.

## Risks / Trade-offs

- The reworded `GIVEN` is less concrete. The cost is one clause; the test
  holds the concrete module.
- If this change archives before `split-the-flow-runtime-from-agent-words`,
  the CLI aborts because the requirements are not living yet. The order is
  in `depends_on`, and `ops/scripts/archive-ready.sh` archives in it.
