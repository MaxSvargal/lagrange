## Why

In Lagrange's `mix prepush` the `affected` step waits for `compile` and
the four build writers (`packages compile alone`, `boundary.packages`,
`gettext`, `ash_codegen`), and those writers run as one chain. `packages
compile alone` sits first in it: it compiles the six kernel packages in
their own directories with warnings as errors, which `boundary.packages`
compiles again right after in the same `_build` (MIX_ENV=test, the same
deps path), and then runs `Ops.Starter.check`, which generates a starter
product in `tmp/starter`, builds a release, starts Postgres in Docker and
boots it. The starter writes nothing the suites read, yet the suites wait
for it. On dev1 the step took 217 s median, 296 s p90 and 428 s max over
29 full runs since 2026-11-15, and 356 s in `7ae68a9f` (MEASURED,
design.md, Evidence); all of it is
on the critical path.

## What Changes

- **One compile serves both checks (`testing/FR-1363`).**
  `boundary.packages` compiles the six kernel packages with
  `--warnings-as-errors` and names a warning as a compile-alone failure of
  that package, so no step compiles them a second time.
- **The starter runs beside the suites.** The starter check becomes its
  own `starter` step after `boundary.packages`; `affected` does not wait
  for it, and a red starter still fails the gate (`testing/FR-1115`).
- **`packages compile alone` leaves the prepush list**; its name stays
  readable in old ledgers and the step summary prints `starter` in its
  place.

## Non-Goals

- The per-package skip of `boundary.packages` and `packages compile
  alone` on an input hash (`testing/FR-1125`, `testing/FR-1289` of
  `spend-the-prepush-on-what-changed`): this change composes with them; it
  moves work, it does not skip it.
- What the starter checks (`engine/FR-450`, `platform/FR-004`,
  `platform/FR-065`, `platform/FR-076`).
- The step kernel, the step classes model and the gate settings drafted on
  `draft/rules-gates`: this change sets one step's class and needs with
  today's `Ops.Gates` fields.
- `package_surface`, `gettext` and `ash_codegen` placement.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1363` (added). It applies `testing/FR-1115` (of
  `run-the-gate-steps-beside-the-suites`) to one step and modifies nothing.

## Impact

- ops: `Ops.Gates` (step list, `@classes`, `@build_writers`, `@slotted`),
  `Ops.Gates.Runs` (`boundary_packages/2` flags and failure text;
  `packages_compile_alone/0` reduced to the starter), `Ops.Starter`
  unchanged; `ops/test/gates/beside_suites_test.exs` (its writers list).
- docs: `docs/agents/gates.md` step table.
- No package or product edit.

## Metric

ESTIMATED: the critical path loses the whole of today's `packages compile
alone` less the compile of the six packages that moves into
`boundary.packages` (which compiles them side by side with the other 19).
Expected saving 150 to 217 s per dev1 prepush (E, against the 217 s
median), up to about 300 s at the p90. Task 1.1 splits today's step into
its compile part and its starter part before any code changes; the saving
is re-stated from that split. Falsified if, after the change, the time
from `compile` end to `affected` start does not fall by at least the
starter part of 1.1 less 30 s.
