## Why

The owner, 2026-12-10, in Russian, translated: "A prepush must never affect landing tasks; it is a fully asynchronous check."

Today the trunk pre-push hook of Gatehouse (`packages/gatehouse/priv/githooks/pre-push:49-50`) refuses a push to `refs/heads/main` or `refs/heads/master` unless `mix gatehouse.passed prepush <head>` finds a recorded `mix prepush` pass on that head (`testing/FR-1190`, added by `stabilize-the-loop-and-main-gate`). So a landing waits a whole suite run, about an hour on RESHER, and every red verdict of that suite (an RSS cap, a flaky test, an overloaded seat) blocks every landing behind it. The landing gate already proves the merged tree: `mix lagrange.land` runs `mix precommit` and `mix openspec.check` on it before it prints the push (`coding-loop/FR-249`), and a green precommit leaves a verdict on that tree (`testing/FR-1113`). The whole proof of `main` already runs after a move: `lagrange-green` proves the mirror's tip (`deployment/FR-295`), `prove-main-on-each-move` (approved) starts it on each quiet tip, a red proof writes `lagrange-green-failed` that `status` shows (`coding-loop/FR-238`), and `repair-a-red-main-by-itself` (approved) keeps one repair item per red sha (`coding-loop/FR-2230`).

## What Changes

- **The trunk pre-push reads the landing's precommit (`testing/FR-1190`).** For a push to `main` or `master` the hook runs `mix gatehouse.passed precommit <sha>`, not `mix gatehouse.passed prepush <sha>`. The id and status check of the pushed tree (`testing/FR-1403`), the `.openspec.yaml`-only exception and every non-trunk check (`gates/FR-066`, `testing/FR-1190/S4`) are unchanged.
- **A range that removes a package still needs the prepush pass (`testing/FR-1190/S5`, `testing/FR-1043`).** Only the prepush's canary step reads the products for a removed package, and `testing/FR-1043` refuses such a push before it lands. The hook keeps that refusal for the rare range that deletes or renames a `packages/<name>/mix.exs`; every other push reads the precommit.
- **`mix gatehouse.passed precommit C` reads the precommit verdict of C's tree (`testing/FR-9158`).** It passes on a green `precommit` verdict of the tree of C (`testing/FR-1113`), on a `precommit` ledger row of C, or on a recorded `prepush` pass of C, which runs every precommit step and more. A red last verdict, a verdict of another tree, or none refuses, with the message of `testing/FR-940` and `testing/FR-1226`.
- **`mix gatehouse.passed.record precommit` records a verdict on the working tree (`testing/FR-1191`).** A product whose `precommit` is a plain mix alias ends it with this step; unlike other gates it records on a dirty tree too, since a precommit runs before its commit and the commit's tree is the tree it checked.
- **`mix gatehouse.alias.check` reads `precommit` beside `prepush` (`testing/FR-1286`).**
- Docs: `docs/agents/gates.md` "Push" and the push row of `docs/agents/testing.md` say the push needs the precommit and the prepush proves `main` after it.

## Non-Goals

- The whole proof itself: when it starts (`prove-main-on-each-move`), how its red is shown (`coding-loop/FR-238`) and repaired (`repair-a-red-main-by-itself`). This change only stops a push from waiting on it.
- The canary and the removed-package check (`testing/FR-295`, `testing/FR-1043`, `testing/FR-1064`): unchanged, still steps of `mix prepush`.
- RESHER's own `precommit` alias: RESHER appends `"gatehouse.passed.record precommit"` when it bumps its Lagrange pin; until then its pushes need the prepush pass as before.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1190` (modified and renamed), `testing/FR-1286` (modified), `testing/FR-9158` (added).
- `gates`: `testing/FR-1191` (modified).

## Metric

- `minutes_a_landing_waits_for_its_push_gate`: today a whole `mix prepush` per landed head, about 60 minutes on RESHER (lane briefs of 2026-12-10) and 28 minutes on Lagrange (`docs/agents/testing.md`, 1678 s, MEASURED 2026-09-26). Target: the read of one verdict, under 10 s.

## Impact

- `packages/gatehouse/priv/githooks/pre-push`, `packages/gatehouse/lib/mix/tasks/gatehouse.passed.ex`, `gatehouse.passed.record.ex`, `gatehouse.githooks.ex`, `gatehouse.alias.check.ex`, `packages/gatehouse/lib/gatehouse/alias_check.ex`, the package's `CHANGELOG.md`.
- Tests: `packages/gatehouse/test/gatehouse/passed_precommit_test.exs` (new), `push_record_test.exs`, `alias_check_test.exs`, `ops/test/pre_push_hook_test.exs`.
- Products: every product that installs the Gatehouse hooks (`testing/FR-1002`). A product with a plain `precommit` alias appends the record step (RESHER), else it keeps today's behaviour through the prepush pass.
