## Why

A gate step can pass without running. The steps run Mix tasks through `task/2`, which calls `Mix.Task.run/2` (`packages/gatehouse/lib/gatehouse/steps.ex:461`, `ops/lib/gates.ex:1011`; 27 steps). `Mix.Task.run/2` runs a task once per VM and returns `:noop` after that. When `raced/2` (`packages/gatehouse/lib/gatehouse/gates.ex:530-549`) runs a step again after a build race or a timed-out `:application_controller` call (`gates/FR-033`), the second run returns `:noop`, and `outcome/2` (`:557-575`) reads any value it does not name as `{:ok, nil}`. So the retry that should decide the step passes it unseen.

Two test-ordering modules also take their base from a hard-coded `origin/main` (`packages/gatehouse/lib/gatehouse/tests/risk.ex:80`, `tests/quarantine.ex:300`), while every other base reader goes through `Gatehouse.Base.ref/1`, which `testing/FR-1214` makes the only source of the base.

## What Changes

- Both `task/2` helpers call `Mix.Task.rerun/2`, so each run of a step runs its task.
- `outcome/2` reads `:noop` as `{:failed, "the step ran nothing"}`.
- `Gatehouse.Tests.Risk.changed/1` and `Gatehouse.Tests.Quarantine`'s merge base take the base from `Gatehouse.Base.ref/1`.

## Non-Goals

- Other values a task returns. Mix tasks fail by raising or with `{:error, _}`, which `outcome/2` already reads.
- Whether `ops/test/gates/preset_coverage_test.exs` should list the steps it skips. That needs the owner's answer, not a fix.
- The `git` calls these modules make. Moving them behind one `Gatehouse.Git` belongs to its own change.

## Impact

- `packages/gatehouse`: `steps.ex`, `gates.ex`, `tests/risk.ex`, `tests/quarantine.ex` and their tests.
- `ops/lib/gates.ex`.
- A repository whose `.gatehouse.exs` or `GATEHOUSE_BASE` names a base other than `origin/main` gets its risk order and quarantine base from that base.

## Consumers

- A product's gate run: a retried step now runs its task again. It costs one more task run only where a retry already happens.
- Cost: none outside a retry.
- Escape hatch: none needed.
