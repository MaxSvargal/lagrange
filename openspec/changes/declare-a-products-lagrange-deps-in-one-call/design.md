## Context

`platform/FR-079` lets a product name the framework checkout in one private
function per `mix.exs`, and `platform/FR-271` gives the root pin the
`lagrange_source/1` form that follows `LAGRANGE_PATH`. Neither product took
them: both write `path: "#{@lagrange}/packages/NAME", env: Mix.env()` per
package, and both root pins are literal. The README's `lagrange/1` returns a
path string, so `env:` is still the author's to remember.

| Evidence | Where |
|---|---|
| literal root pin | Axonn `axonn@3c750c545:mix.exs:61-66`, Reelsberry `reelsberry@9cc7d9279:mix.exs:64-69` |
| `@lagrange` attribute | Axonn `axonn@3c750c545:apps/axonn/mix.exs:4` and three more |
| `env: Mix.env()` by hand | Axonn 22 lines, Reelsberry 8 |
| igniter glue | Axonn `axonn@3c750c545:apps/axonn/mix.exs:64-65`, Reelsberry `reelsberry@9cc7d9279:apps/reelsberry/mix.exs:37` |
| test stack hidden in dev | `packages/lagrange_test_kit_web/mix.exs:60-77` |
| template against the framework lock | `packages/lagrange_kernel/mix.exs:100` |

## Goals / Non-Goals

Goals: a product adds a Lagrange package with one call, and any
`mix deps.get` fetches what the product's tests compile. Non-goals are in
the proposal.

## Decisions

### D1 - `lagrange/1` returns the dependency options

`lagrange(:name)` returns `[path: Path.join([checkout(), "packages",
"name"]), env: Mix.env()]`, where `checkout()` is `LAGRANGE_PATH` else the
umbrella root's `deps/lagrange`. An app appends its own options with `++`.
The function stays private to each `mix.exs`, as `platform/FR-079` says,
and the upgrader writes it, so no file outside the product is read before
deps exist. Enforcement: `Lagrange.Product.Wiring.findings/1` names a
`path:` into the checkout outside `lagrange/1` and an `env:` written beside
a `lagrange(...)` call (`platform/FR-318/S3`).

Rejected: a Mix archive installed through `mise.toml`, which adds an install
step a fresh clone fails without; a `.exs` file in `deps/lagrange` required
from `mix.exs`, which is absent on a fresh clone, the gap Axonn's
`if File.exists?(gate_slot)` hides today.

### D2 - The upgrader rewrites both forms

`Lagrange.Product.Upgrade.RootPin` already rewrites the literal root pin
(`platform/FR-271/S3`). A sibling rewrite turns each
`{:x, path: "#{@lagrange}/packages/x", env: Mix.env()}` and
`{:x, path: lagrange("x")}` into `{:x, lagrange(:x)}` plus any other
options, and replaces the attribute with the function. A line it cannot
parse is left and reported, as `platform/FR-079` does for `lagrange.exs`.

### D3 - A package's needs are declared where the package is loaded

Mix loads a path dependency's `mix.exs` in the env its `env:` names, and a
product passes `Mix.env()`. So a package's own `only: :test` drops its stack
whenever the product fetches in `:dev`, and `optional: true` leaves the
product to declare it. `lagrange_test_kit_web` drops `only:` from its stack;
the product's `only: :test` on the kit keeps it out of a release.
`gatehouse` declares `{:igniter, "~> 0.6", only: [:dev, :test], runtime:
false}`. Enforcement: a kernel test, `packages/lagrange_kernel/test/lagrange/package_deps_test.exs`,
reads every `packages/*/mix.exs` from the repository root (the Lagrange
root has no suite of its own; `lagrange_admin_kit/test/platform/` reads
package files the same way) and
fails on an `optional: true` dependency the package's compile reaches, and
on an `only: :test` dependency of a package whose usage rules say it is
taken `only: :test` (`platform/FR-319/S2`).

Rejected: running `MIX_ENV=test mix deps.get` everywhere (the lane gate fix
of `prepare-every-loop-host-clone-the-same-way` does it as well, but a
person's plain `mix deps.get` would still miss the stack).

### D4 - The template reads the product's lock

`Template.build/3` passes the product's `mix.lock` as `MIX_LOCKFILE` when it
runs inside a product, so every dependency it compiles resolves at the
product's version. A drift between the two locks is printed once per run
with both versions; the build goes on. This is
`align-the-test-template-with-the-products-lock` task 1.2 widened from `ash`
and `boundary` to every dependency, and its early-fail precommit step (task
1.3) becomes a report under the product rule.

### D5 - A lock drift is a report; the build goes on

2026-11-21, decided by the orchestrator. The early-fail step of
`align-the-test-template-with-the-products-lock` (its task 1.3) prints each
drifted dependency with both versions and exits 0; the template build
goes on and compiles the product's version (`platform/FR-320/S1`). Only a
lock that does not resolve fails, because nothing can be built from it
(`platform/FR-320/S2`).

### D6 - The transitive `live_optimistic` line goes upstream

2026-11-21, decided by the orchestrator. `usage_rules.sync` 1.2.8 keeps only
the dependencies that a `deps:` list of the root or an umbrella app names
(`discover_deps/1` of `mix usage_rules.sync`, Axonn's locked 1.2.8),
so Axonn declares `live_optimistic` again
(`axonn@3c750c545:apps/axonn_web/mix.exs:62-63`) for the sync to see it.
The change raises this with the package's authors and writes no code: the
issue text is in `person/001-file-the-transitive-deps-issue-with-usage-rules.md`,
and the owner files it (task 4.3). Axonn's line stays until a release
reads such dependencies.

## Reuse record

| Need | Reused | Why not new |
|---|---|---|
| one place for the checkout | `platform/FR-079` private function | already the rule |
| root pin following `LAGRANGE_PATH` | `lagrange_source/1`, `Upgrade.RootPin` | shipped, only not adopted |
| naming a leftover form | `Lagrange.Product.Wiring.findings/1` | the existing finder |
| template lock source | `align-the-test-template-with-the-products-lock` 1.2 | the owner of the code |
| new code | the app-file rewrite, two Wiring findings, one kernel test | nothing covers them |

## Risks / Trade-offs

- [Every product lock changes on the next fetch] -> adoption runs on
  Reelsberry first, whose tree is smaller, then Axonn.
- [The rewrite misreads an unusual dependency line] -> it leaves the line and
  reports it (D2).

## Migration Plan

1. Ship D3 and D4 in the packages.
2. Ship the rewrite and the Wiring findings.
3. Each product runs `mix lagrange_kernel.upgrade` and deletes its glue.
