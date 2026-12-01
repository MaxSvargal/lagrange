## Context

`merge-the-checks-like-spec-deltas` (approved) gives checks a home in code
and a delta in the change. This change folds every other mechanism into
that one and moves the old specs over.

## Decisions

### D1. The scenario id is the only key

Two tag systems mean two coverage reports that disagree. The subject key
survives only for a framework module's own behaviour, where no scenario
exists, and is written by the same macro, so one report reads both.

### D2. The scenario map is computed, never written

A hand list of 1388 rows drifts from the tests it points at; the check
modules and the derived suites already say which scenario they prove.
`validate` computes the map; `contract.yaml` keeps the interface.

The map has four sources and no other: the `requirement:` and scenario
ids of check modules, the scenario ids a derived suite claims, the rows
of `openspec: [coverage:]` that prove a product scenario by a platform
id (`prove-a-products-scenario-by-a-platform-test`), and the keys of a
kit's example tests. Every view of "what proves this scenario" is
rendered from it: the weekly report, `validate`'s missing-check finding
and the kit README's `Proves` column, which
`name-the-scenarios-each-kit-entry-proves` asked for as a separate table
check.

### D7. One public entry

`Lagrange.Checks` is the only DSL a check author writes. `Lagrange.Examples`
(the table and property engine) and the invariants kit stay as its
engine and are not `use`d directly in new checks; existing companions
keep working and move by the migration. Two public DSLs for one concept
would split the report and the docs again.

### D3. Migration options weighed with the owner

- On approval only: the approval commit may hold only its change folder, so
  approval cannot rewrite tests; it appends tasks instead. Chosen, for new
  and modified requirements.
- One big sweep: a huge diff against running lanes, coverage at risk.
  Rejected.
- Ratchet on touch without tasks: easy to forget. Kept only as the gate on
  new plain tests.
- Generated migration changes in idle time: chosen, for requirements no
  change touches.

### D4. Mechanical steps run by tool, judgment by agents

Moving files, computing the map and writing property stubs need no agent;
turning a hand test into a property or a table does.

### D5. One requirement, one writer

Archive replaces a home file whole. A migration change and a product
change on the same requirement are serialized by the loop's lock on the
requirement id, so an archive never meets a home edited behind it.

### D6. Outside oracles feed rows, they do not gate lanes

An outside system (the 1C stand) is slow, shared and can be down. Its
answers are recorded when a scenario is written and replayed as rows; a
nightly differential run compares live answers on drawn inputs, and each
difference becomes a row, a defect or a stated deviation in the spec.

## Risks

- A requirement without a stated invariant gets no property stub; the
  migration task names the rung the agent chose and why.
- The idle generator could flood the queue: it keeps at most one open
  migration change per capability.
- A property that fails only under load or on a rare draw makes a lane
  gate flaky. A property check runs with the gate's seed and a bounded
  run count, prints the shrunk input with that seed, and a red property
  is reproduced by rerunning with the printed seed, never retried.

## Open questions

None for the owner; the shape follows the owner's answers of 2026-12-01.
