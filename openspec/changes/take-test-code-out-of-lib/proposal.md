## Why

70 files and 10,917 lines of test code live under `lib/` behind `if Mix.env() == :test`. They inflate each package's `api.snapshot` by hundreds of rows (engine 98 modules and 1,643 rows, kernel 32 and 594, hosting 22 and 894), so a test helper's arity reads as a public promise. A reader of `lagrange_engine/lib` cannot tell product code from conformance kits.

Depends on: nothing here. It lands before `version-the-public-surface`, so test rows never get a deprecation window.

## What Changes

- **A `test_kit/` directory per owning package.** It compiles only under `elixirc_paths(:test)` and ships in `package.files`. Module names stay, so callers do not change.
- **Snapshots lose the test rows.** Test kits get a surface of their own, `test_kit.snapshot`, with the same breaking rules.
- **Gates read the new path.** Tier, surface and references include `test_kit/**`, and `.gatehouse.exs:72,144` and `ops/lib/kit_surface.ex:94` follow.
- **A gate stops new ones.** A `lib` file wrapped in `Mix.env() == :test` fails.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: where a package's test code lives.

## Impact

- `lagrange_engine` 51 files, `lagrange_test_kit_web` 9, `lagrange_kernel` 5, `lagrange_hosting` 2, `lagrange_resource` 2, `lagrange_storage` 1, and their `mix.exs` files.
- `gatehouse`: tier and surface paths. `.gatehouse.exs`, `ops/lib/kit_surface.ex`.
- `lagrange_billing` and `lagrange_storage` gain `elixirc_paths`.
- Axonn's `ops/lib` (3 callers) and `dev/mix_tasks` (3), unverified until task 1.1.

## Non-Goals

- Removing `env: Mix.env()` from path deps. Nine in-body branches and others still need it, including `engine/clock.ex:42` and `resource/lagrange/env.ex:15`, so those lines stay. The first review's claim that they could go was wrong.
- One shared kit package, which Mix refuses: `a (only: :test) → kit → a` fails with "another project with same name".
- Renaming test modules.
- Moving Mox definitions, of which there are none.

## Consumers

- Axonn, with 1,207 references in 568 test files, and `apps/axonn_web/lib/axonn_web/router.ex:184` behind `compile_env(:test_session_routes)`.
  Cost: no rename. The router line must compile only in test.
  Escape hatch: module names stay, so a miss is a compile error.
- Reelsberry, with 8 references in 4 files and `config/test.exs:97`.
  Cost: none expected.
  Escape hatch: same.
