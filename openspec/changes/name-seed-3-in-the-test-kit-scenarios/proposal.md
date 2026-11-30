## Why

The owner asked on 2026-11-24 to "refactor the platform", and every risk the review found becomes a draft. Two scenarios of the test-kit spec on main name the seed function by an arity the kit no longer lists:

- `testing/FR-055/S1` says the surface holds `seed!/2` (`openspec/specs/test-kit/spec.md:353`).
- `testing/FR-058/S2` says each generated row comes from `seed!/2` (`openspec/specs/test-kit/spec.md:532`).

Train `land/train12b-1124` landed on main as f93c3ab85 on 2026-11-24. With it, the approved change `make-the-test-kits-catch-a-products-faults` (task 3.2) moved the surface entry to `{LagrangeTestKit.Seed, :seed!, 3}` (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:150`), where `seed!/3` takes `tenant:` (`packages/lagrange_test_kit/lib/lagrange_test_kit/seed.ex:21-22`). That change adds `testing/FR-1087` but modifies neither scenario. So the spec now names a surface entry the kit does not list (it was `{LagrangeTestKit.Seed, :seed!, 2}` at `lagrange@526adf831cb9:packages/lagrange_test_kit/lib/lagrange_test_kit.ex:150`).

### Open changes matched

- `make-the-test-kits-catch-a-products-faults` (main, approved; its code landed with train 12b in f93c3ab85): changes the code, README, usage rules and `ops/test` surface test to `seed!/3`. Its spec delta adds `testing/FR-1086` to `FR-1088` and modifies `FR-296` and `FR-304`, not `FR-055` or `FR-058`. This draft depends on it.
- `read-the-kit-hygiene-rows-from-lagrange-gen` (main, draft): modifies `testing/FR-055` to add S6 to S8 and restates S1 with `seed!/2`. It does not cover this fix. Whichever of the two archives second rebases its `FR-055` delta onto the other's text.
- No branch under `origin/draft/*` or `origin/land/*` changes either scenario's text.

## What Changes

- `testing/FR-055/S1` names `seed!/3` as the surface entry.
- `testing/FR-058/S2` names `seed!/3` as where generated rows come from.
- The tests that carry those scenarios name `seed!/3` in their labels and messages.

`seed!/3` keeps both defaults (`attrs \\ %{}`, `opts \\ []`), so every `seed!(Resource)` and `seed!(Resource, attrs)` call still works. Nothing else in either requirement changes.

## Non-Goals

- Changing `LagrangeTestKit.Seed` or the generators. That is `make-the-test-kits-catch-a-products-faults`.
- The other scenarios of `testing/FR-055`, which `read-the-kit-hygiene-rows-from-lagrange-gen` extends.

## Capabilities

### Modified Capabilities

- `test-kit`: `testing/FR-055` (S1) and `testing/FR-058` (S2) name `seed!/3`.

## Impact

- Specs: `openspec/specs/test-kit/spec.md` at archive.
- Tests: `packages/lagrange_app/test/promoted/publish_the_test_kit_as_one_surface/publish_the_test_kit_as_one_surface_test.exs` (one label), `packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/generated_test_forms_test.exs` (a test name and a message).
- No code change.
