## Context

`Ops.Gates.list(:prepush)` puts `compile`, then the writer chain, then the
`affected` step whose `needs` are `compile` and `@build_writers`
(`packages compile alone`, `boundary.packages`, `gettext`, `ash_codegen`);
`ops/test/gates/beside_suites_test.exs` (`testing/FR-1115/S1`) asserts
those needs. `Ops.Gates.Runs.packages_compile_alone/0` runs `mix compile
--warnings-as-errors` (MIX_ENV=test, `MIX_DEPS_PATH` the root deps) in
each of `lagrange_engine`, `lagrange_kernel`, `lagrange_billing`,
`lagrange_storage`, `lagrange_model_access` and `lagrange_resource`, then
`Ops.Starter.check/1`. `Runs.boundary_packages/2` runs `mix compile
--no-protocol-consolidation` (plus `--force` when the boundary references
are missing) in every covered package, side by side, with the same
MIX_ENV and deps path, and reads its output for boundary warnings.

`Ops.Starter.check/1` seeds `tmp/starter/_build/{dev,test}` from the
root `_build`, generates the starter, compiles it, builds a dev release,
starts a Postgres container and evaluates code in the release. It reads
the root build and writes only under `tmp/starter`. The precommit list
already leaves `packages compile alone` out.

## Evidence

dev1 ledger `dev1-lagrange-ledger.tsv`, 29 full prepush runs since
2026-11-15 (MEASURED 2026-11-18, prepush profile):

| step | median | p90 | max |
|---|---|---|---|
| packages compile alone | 217 s | 296 s | 428 s |
| boundary.packages | 613 s | 845 s | 1274 s |

In `prepush-7ae68a9f.log` (2026-11-17) `packages compile alone` took
356 s, and "==> affected" follows "boundary.packages: clean" at once.
The Mac ledger (26 runs): `packages compile alone` 81 / 270 / 433 s.

## Goals / Non-Goals

**Goals:** nothing the suites do not read stands between `compile` and
`affected`; each kernel package compiles once per gate.

**Non-Goals:** those of the proposal.

## Decisions

**D1. Fold the compile-alone check into `boundary.packages`.** Both run
the same `mix compile` in the same package directory and `_build`; only
the flag differs. Passing `--warnings-as-errors` for the six packages
makes one compile carry both verdicts. A non-zero exit whose output holds
a warning and no boundary finding is reported as "<package>: does not
compile alone" with the warning lines, so the message a person sees today
from `packages compile alone` keeps its meaning. Alternative: keep the
step and skip it on a hash (`testing/FR-1289`): it removes the repeat
only when nothing changed, and leaves the starter on the chain.

**D2. The starter is a `:reads` step after `boundary.packages`.** It reads
the root `_build` that `compile` wrote and the package sources; it writes
only `tmp/starter`, which no suite reads. It keeps a slot (`@slotted`) so
on a one-slot seat it runs in sequence with the lanes (`testing/FR-1115`
S3). `needs: ["boundary.packages"]` keeps it after the build is settled,
so the root `_build` it seeds from is not rewritten under it.

**D3. Precommit is unchanged in what it runs.** `boundary.packages` in the
precommit gains the warnings flag only for the six packages, which the
root `compile --warnings-as-errors` step already holds to the same bar
for the code they share; the starter stays out of the precommit, as
`packages compile alone` is today.

**D5. `gettext` reports per package (`testing/FR-1426`).**
`Runs.catalogues/2` checks each due package in its own directory with
`MIX_ENV=test` (`mix gettext.extract --check-up-to-date`, then a merge
into a copy), which compiles into that package's `_build`, so it is a
writer and the suites wait for it today (`@build_writers --
@per_package_writers`, `ops/lib/gates.ex:1014`). It joins
`@per_package_writers`; `Runs.build_writers/1` returns `"gettext"` with
the packages that have `priv/gettext` beside `boundary.packages`; on a
whole run, `catalogues/2` marks each package skipped on its hash `:done`
at start and each checked package `:done` or `:failed` as its check ends,
as `boundary_packages/2` does with `built/2`. On a diff run it holds its
packages until the step ends, as `boundary_packages/2` does, since the
registry's `ended/2` marks them by the step's status. The check stays
sequential (Non-Goals): side by side checks are a separate question of
CPU on a loaded seat. Alternative: take `gettext` off the suites' needs
with no registry entry. Rejected: a lane could start while its package's
`_build` is being written, the race `testing/FR-1124` exists to prevent.
Evidence: dev1 median 156 s, 124 s in `cc96d169`; Mac 4.31 h since
2026-11-18 (MEASURED 2026-11-20, read only).

**D4. Old names.** The ledger and the catch store keep their rows under
`packages compile alone`; no reader keys a decision on that name except
`@slotted` and `@build_writers`, both edited here.

## Risks / Trade-offs

- [A warning that appears only in a cold compile] -> the flag behaves as in
  today's step; Elixir reports the warnings of unchanged files with
  `--warnings-as-errors`, as the current step relies on.
- [The starter fails late] -> it now ends beside the suites rather than
  before them; `testing/FR-1115` reports it with its fix after the suites,
  and the fail-fast flag of `testing/FR-1123` stops waiting work when it
  goes red.
- [A Docker-bound step beside the suites on a loaded seat] -> it holds a
  slot like today; seat admission (`draft/rules-gates`) decides the rest.

## Reuse record

- `Ops.Gates.Runs.boundary_packages/2`: extended (a flag per package and a
  failure text), not copied.
- `Ops.Starter.check/1`: reused unchanged as the new step's body.
- `Gatehouse.Tests.BuildRegistry` (`testing/FR-1124`) and
  `@per_package_writers`: D5 adds a writer to both, no new wait.
- `Ops.Gates.Runs.catalogues/2` and its project hash (`testing/FR-1290`):
  extended with marks, not copied.
- `Gatehouse.Gates` needs and slots (`testing/FR-1115`): reused; no new
  scheduling.
- `spend-the-prepush-on-what-changed` `testing/FR-1125`: composes; its
  project hash will skip the six packages' compile with the others.

## Forward review

### Related changes

- `run-the-gate-steps-beside-the-suites` (`testing/FR-1115`, applied).
- `spend-the-prepush-on-what-changed` (composes; its task 2.1 keys `Runs.packages_compile_alone/0`, which becomes the starter step's body: the hash of `testing/FR-1289` then keys the starter step).
- `run-the-read-only-gate-steps-beside-the-writers` (same direction for
  other steps; not changed).
- `draft/rules-gates` (one check kernel): this change uses today's step
  fields; when the kernel lands the step moves with every other step.

### Options

Two-way door: a step list edit and one compile flag; restoring the old
list restores today's order.

### Load and time budget

Removes six package compiles (incremental, seconds each on a warm seat)
and moves the starter (the larger part, measured by task 1.1) off the
critical path. Adds nothing.

### Complexity

Unchanged: one compile per covered package, 25 today.

### Resource bounds

The starter's Postgres container and `tmp/starter` as today; it now
overlaps the suites, so the seat holds one more slot during them.

### Recursion and re-entry

None.

### Failure and degraded mode

A red starter fails the gate after the suites (S3); a kernel warning fails
`boundary.packages` by name (S2), and the suites, which need it, are
skipped as they are today after a red writer.

### Security and tenancy

n/a: no secret, tenant or trust boundary.

### Public interface

The prepush summary shows `starter` instead of `packages compile alone`.
`mix gatehouse.step "packages compile alone"` stops resolving; `mix
gatehouse.step starter` replaces it.

### Observability

The step events give `boundary.packages` end and `affected` start; the
gap between `compile` end and `affected` start is the measure (task 3.1).

### Second and third step

`gettext` follows in this change (D5). `ash_codegen` is the next writer on
the chain; it can follow the same reading once it keys its work per
package.

### Grounding

`ops/lib/gates.ex` (`@build_writers`, `@classes`, `@slotted`, the step
list), `ops/lib/gates/runs.ex`, `ops/lib/starter.ex`,
`ops/test/gates/beside_suites_test.exs`; dev1 ledger statistics in the
prepush profile of 2026-11-18.
