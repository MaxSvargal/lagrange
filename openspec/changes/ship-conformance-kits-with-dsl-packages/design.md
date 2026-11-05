## Context

See proposal.md, Why. The transitions kit was built for one declaration
and lives in `lagrange_resource`'s `test/support`, which a package
reaches only by depending on `lagrange_resource` with `env: Mix.env()`
(`lagrange_engine/mix.exs:81`) and a product does not reach at all.

## Decisions

### D1. The kit ships in the owner's `test_kit/`, compiled in test only

A kit lives where `take-test-code-out-of-lib` puts a package's test code:
`test_kit/` in the owning package, in `elixirc_paths(:test)` and in
`package.files` (`testing/FR-928`). A product's test build reaches it
through `env: Mix.env()` on the dependency, which that change keeps for
other reasons. Rejected: the kit in `lib`, compiled always, which puts
test code into a release.

## Reuse record

- `Lagrange.Resource.Test.Transitions`: moved unchanged in behaviour.
- `take-test-code-out-of-lib` (`testing/FR-928`): the home and the build
  rule.

## Risks / Trade-offs

- [A product still finds each kit by name] -> accepted until a third
  derived kit makes one entry point worth its cost (Deferred).

## Enforcement

`testing/FR-1012/S1` builds a product's tests and its release.

## Deferred

By the owner's simplification review (2026-11-05):

- **The law kit contract and the laws entry point** (was
  `testing/FR-1010`: `LagrangeTestKit.Law`, `use LagrangeTestKit.Laws,
  domains: [...]`, keys `law:<kit>:<module>/<law>`, and the laws suite as
  a seventh framework form of `testing/FR-011`, was in `testing/FR-1012`).
  The two other kits it was for are deferred or reshaped:
  `declare-invariants-once` is deferred, and the screen suite of
  `derive-screens-from-declarations` is a surface kind. Build it when a
  third declaration-backed kit lands and a product calls more than two
  kits per resource.
- **The coverage ceiling for unwalked declarations** (was
  `testing/FR-1011`). It reads the laws suites the contract would add.
  Build it with the contract.

## Open Questions

None.
