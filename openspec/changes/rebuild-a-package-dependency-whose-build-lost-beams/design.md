## Context

`Gatehouse.Tests.DepBuilds.mark_stale/2` removes the scm stamp of a stale Hex package in a package directory's own build
before that directory compiles (`testing/FR-1547`). It judged staleness by lock rows and stamp times only, so a build whose
beams went missing after its stamp was written looked current.

## Decisions

### D1. What is torn

A built Hex package is torn when its `ebin/<app>.app` lists a module whose `<module>.beam` is not in that `ebin`. A package
with no readable `.app` is left alone, so a dependency that builds no application never loops. A torn package joins the
seeds of the existing dependents walk, so its readers are rebuilt with it, as for a moved lock row.

Rejected: reading the Erlang and Elixir compile manifests. Their formats are Mix's internals and change between versions;
the `.app` is OTP's.
Rejected: refusing to skip on a recorded hash. The hash keys the tree, which did compile alone; the red came from the seat's
build, and the marking fixes that build whatever the hash says.

## Evidence

1. Gate host, read on 2026-12-02: `/home/gate/lane-gate/lagrange/packages/lagrange_engine/_build/test/lib/opentelemetry_api/ebin`
   holds 5 beams (all `Elixir.OpenTelemetry.*`, of 2026-11-20) and `opentelemetry_api.app`; the directory's mtime is
   2026-12-01 23:09. Its `.mix/compile.elixir_scm` names Elixir 1.20.4, OTP 29 and the lock's `opentelemetry_api` row, and its
   `compile.erlang` still lists the Erlang beams. Seat 24 (`lagrange-24`) holds the same 5 beams; seats 2 to 23 hold 24.
2. `hotfix-slotacct-1202b` ran on seat 6 and passed "packages compile alone"; `hotfix-shimdeps-1202` and
   `hotfix-shimdeps-1202b` ran on seat 1 and failed it with the warnings in the proposal; `hotfix-parkceil-1202b` ran on seat 1
   on main's tree and skipped the engine on its recorded hash.
