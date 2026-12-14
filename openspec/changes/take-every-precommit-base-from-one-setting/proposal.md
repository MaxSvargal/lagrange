## Why

A commit in a product worktree was blocked on 2026-11-25 by a step that compared against a stale local `main`. Lane `rsmetakey-1125` (RESHER) had a one-line fix, verified green, and could not commit it: its worktree came from a checkout whose local `main` was 15d3855e, 1602 commits behind `origin/main` 2db917e6. `mix lagrange.migrations.check` called a migration added on `main` "added" and unclassifiable, and no flag or variable could move its base. The read-only-paths step had an override (`RESHER_BASE_REF`), the migrations step had none, so one precommit ran two bases at once.

Each precommit step picks its base on its own, and several of them default to the local branch `main`, which any checkout may leave behind (see `## Evidence`).

## What Changes

- **One base for a precommit** (`testing/FR-1556`). Every step of `mix precommit` that compares against a base takes it from `Gatehouse.Base.resolve/1`: `--base`, else `GATEHOUSE_BASE`, else the `base:` setting of `.gatehouse.exs`, else the origin default branch (`origin/HEAD`, as `origin/main`), and only when the repository has no remote the local `main`. A step never reads the local `main` while a mirror ref of the same name exists.
- **`mix lagrange.migrations.check` reads it.** Its `--base` default becomes `Gatehouse.Base.ref/1` instead of `git merge-base main HEAD`. The step prints the base it used.
- **A product's own override stops being the only door.** A step with its own variable (RESHER's `RESHER_BASE_REF`) keeps it as an alias that sets the same one setting, so two steps cannot disagree in one run.
- **A disagreement is refused.** When the steps of one run would resolve two different bases, the precommit ends before the first step and names both.

## Non-Goals

- Moving or fast-forwarding anyone's local `main`. A checkout that holds `main` for another worktree keeps it.
- The loop's base merge (`bring-the-base-by-its-mirror-ref`, `coding-loop/FR-805`), which resolves the base by its mirror for the loop's merge step. This change is the same rule for the precommit steps.
- The diff selection of a prepush after the base moved (`testing/FR-1316`).

## Capabilities

### Modified Capabilities

- `testing`: the base of every precommit step comes from one setting.

## Impact

- `packages/gatehouse` (`Gatehouse.Base`): the default when no setting is given.
- `packages/lagrange_kernel`: `Mix.Tasks.Lagrange.Migrations.Check` and its doc.
- Each product's precommit alias: steps with their own base variable read the one setting.

## Evidence

- `packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex:114` runs `git merge-base main HEAD` with no override, and the moduledoc at `:23` says `--base` defaults to that.
- `packages/gatehouse/lib/gatehouse/base.ex:4` and `:50-56`: `Gatehouse.Base.resolve/1` falls to `main` last, the local branch.
- `packages/gatehouse/lib/gatehouse/tests/quarantine.ex:300`, `packages/gatehouse/lib/gatehouse/tests/risk.ex:80` and `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_done.ex:16` name `origin/main` by hand, so they ignore `GATEHOUSE_BASE`.
- MEASURED 2026-11-25 on dev1, RESHER lane `rsmetakey-1125` (`~/lanes/rsmetakey-1125.md`): local `main` 15d3855e, `origin/main` 2db917e6. The read-only-paths step reported 139 violations until `RESHER_BASE_REF=origin/main`; `lagrange.migrations.check` reported `priv/repo/migrations/20261111120000_baseline.exs` as added and unclassifiable, with no override. The commit was blocked and only a worktree from a checkout with a current `main` (2026-11-26, lane `rsmetakey2-1126`) let it through.
- MEASURED 2026-11-26 on dev1, lane `migbase-1126` (this change's own push): the shared clone's local `main` is stale, so `base: main (from default)` made the pre-push `unreserved ids` step list 336 ids as added by the lane; `GATEHOUSE_BASE=origin/main git push` passed. The same default, the same fix, a second step.
- Related drafts read: `bring-the-base-by-its-mirror-ref` (the loop's merge step only), `refresh-a-queued-prepush-on-a-moved-main` (prepush refresh), `declare-gatehouse-settings-in-one-schema` (names the `base:` setting, no precommit rule).

## Consumers

- `.githooks/pre-commit` in RESHER runs `mix precommit`, whose read-only-paths step reads `RESHER_BASE_REF` and whose migrations step is this repository's `lagrange.migrations.check`.
  Cost: none beyond taking the pin; the one setting replaces the second door.
  Escape hatch: `GATEHOUSE_BASE` or `base:` in `.gatehouse.exs` names any base, and a repository with no remote keeps the local `main`.
- Axonn and Reelsberry run the same precommit through the pin and gain the same default.
