## 1. Spark DSL

- [x] 1.1 Rewrite `Lagrange.Deliverables` on Spark with a verifier. Verify: axonn's `deliver_run_results/deliverables_test.exs` and Reelsberry's `deliverables_test.exs` pass unchanged against this pin; a new Lagrange compile-failure test for an unknown placeholder and for a duplicate deliverable name; oracle: the `deliverables/0` value for Reelsberry's declaration.
  - Decided 2026-10-29: the checks run in a transformer (`Lagrange.Deliverables.Transformers.Check`), not a verifier, as `Lagrange.Engine.Pipeline.Dsl.Transformers.Check` does: Spark prints a verifier's error as a warning, and the task asks for a compile failure. Duplicate flows and duplicate deliverables are refused there too, so Spark's `identifier:` is not used.
  - Decided 2026-10-29: types and placeholders are checked at compile time only for a flow named by its `Lagrange.Engine.Flow` module, placeholders only when the flow has no map step (a map item's keys are run data). A flow named by its registered name, as Reelsberry's `:ad`, compiles as today and is left to `verify!/3`. The syntax is unchanged: `flow` already takes an atom.
  - Decided 2026-10-29: `agents/FR-489` is added to Lagrange's new `agents` capability verbatim, keyed by `test/lagrange/deliverables_test.exs` (S1, S2); axonn removes its copy in its adoption change.
  - Fault-injection: allowing a second flow and deliverable and skipping the module check fails the four compile-failure tests (6/10).
  - Unverified here: axonn's promoted test and Reelsberry's `deliverables_test.exs` against this pin run in their adoption lanes; they use only `deliverables/0`, `verify!/3` and `Naming`, whose signatures are unchanged.
- [x] 1.2 CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
