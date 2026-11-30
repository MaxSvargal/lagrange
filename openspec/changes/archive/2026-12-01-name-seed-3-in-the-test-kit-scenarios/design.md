## Context

`LagrangeTestKit` declares its public surface as one list, and `testing/FR-055/S1` lists what the surface holds. `testing/FR-058/S2` says generated tests seed their rows through the kit's seed function. Both name it with its arity.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, as dev2, on Lagrange main f93c3ab85 (train `land/train12b-1124`, landed that day) and the main before it, 526adf831:

- Main spec: `seed!/2` at `openspec/specs/test-kit/spec.md:353` (`FR-055/S1`) and `openspec/specs/test-kit/spec.md:532` (`FR-058/S2`). No other line of `openspec/specs` names `seed!/2` (`grep -rn 'seed!/2' openspec/specs`: 2 lines).
- Code on f93c3ab85: `entry: {LagrangeTestKit.Seed, :seed!, 3}` at `packages/lagrange_test_kit/lib/lagrange_test_kit.ex:150`, set by commit 6093879d7 "make-the-test-kits-catch-a-products-faults 3.2: list the new kit surface". On 526adf831 it was `{LagrangeTestKit.Seed, :seed!, 2}` (`lagrange@526adf831cb9:packages/lagrange_test_kit/lib/lagrange_test_kit.ex:150`). `def seed!(resource, attrs \\ %{}, opts \\ [])` is at `packages/lagrange_test_kit/lib/lagrange_test_kit/seed.ex:22`.
- f93c3ab85 already names `seed!/3` in `docs/agents/testing-practices.md:17`, `packages/lagrange_gen/usage-rules.md:26`, `packages/lagrange_test_kit/README.md:60`, `packages/lagrange_test_kit/usage-rules.md:34` and `ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs:138`.
- f93c3ab85 still names `seed!/2` in three test lines: `packages/lagrange_app/test/promoted/publish_the_test_kit_as_one_surface/publish_the_test_kit_as_one_surface_test.exs:349` (the label of the `seed!(` pattern) and `packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/generated_test_forms_test.exs:253` and `:287` (a test name and its failure message). `testing/FR-055/S1` is still a row of `ops/baselines/unlinked_scenarios.baseline:804`.
- The approved change's spec delta (`openspec/changes/make-the-test-kits-catch-a-products-faults/specs/testing/spec.md`) holds ADDED `FR-1086` to `FR-1088` and MODIFIED `FR-296` and `FR-304`: 0 lines of `FR-055` or `FR-058`.

- MEASURED 2026-12-01 at archive, Lagrange main 2de414118007 plus lane archive3-1201: `read-the-kit-hygiene-rows-from-lagrange-gen` archived first, so this change's `FR-055` delta was rebased onto its text (S6 to S8 copied in, `seed!/2` to `seed!/3` in S1). After the archive `grep -rn 'seed!/2' openspec/specs` prints 0 lines.

## Goals / Non-Goals

**Goals:** the spec names the surface entry the kit lists, and the tests that carry the two scenarios say the same.

**Non-Goals:** any code change; any other scenario.

## Decisions

### D1. Modify the two requirements whole, change one token each

The MODIFIED delta copies `testing/FR-055` and `testing/FR-058` from main as they are, headings included, and changes only `seed!/2` to `seed!/3` in S1 and S2. A MODIFIED delta replaces the whole requirement at archive, so any other difference would be an unreviewed edit.

### D2. Depend on the change that moved the code

`depends_on: [make-the-test-kits-catch-a-products-faults]`. Its code is on main since f93c3ab85; the dependency keeps this delta from archiving before that change's own, so `testing/FR-1087` and the `seed!/3` it adds reach the spec together.

## Risks / Trade-offs

- `read-the-kit-hygiene-rows-from-lagrange-gen` modifies `testing/FR-055` too. The second to archive must carry the first's text: its S6 to S8 and this change's `seed!/3`. Each delta is small, so the rebase is by hand.
