## Why

A coder told that eleven gate steps failed when one did spends its turn on ten steps that never ran. `Lagrange.Loop.Gate.parse/2` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:489`) makes a finding of every name in the summary line, and gatehouse's summary (`packages/gatehouse/lib/gatehouse/gates.ex:1666`) names the failed and the skipped steps in one list (MEASURED on host 217, 2026-11-20, Reelsberry run e8ac4c9d).

## Evidence

- 2026-11-20, host 217, Reelsberry `pick-from-the-staff-library` task 1.1: the run's check recorded `failing=["deps.unlock","quarantine","dead_paths","usage_rules","graph","tier","connection","scenario links","host playbook","restated deps","encapsulated libraries"]` and resumed the coder with all eleven. The same tree's `mix precommit` reported `1 failed, 10 skipped`: only `deps.unlock` ran red.
- `coding-loop/FR-525/S2` asserts the current reading: `1 failed, 1 skipped: credo, dialyzer` gives findings for both steps.

## What Changes

- Gatehouse's summary line lists the failed steps before the skipped ones.
- The loop makes findings of the first N names only, N the summary's failed count; the skipped steps go to the coder as not run, behind the failed ones (`coding-loop/FR-525`, modified).

## Non-Goals

- Changing which steps a red skips.

## Impact

`packages/gatehouse` (summary order), `packages/lagrange_loop` (`Gate.parse/2`, fixture `two_steps.txt`).

## Consumers

- Reelsberry's loop, on a red early step: the coder's resume names `deps.unlock` alone (`packages/lagrange_loop/lib/lagrange/loop/gate.ex`).
  Cost: a skipped step that would also fail shows up one round later.
  Escape hatch: none needed; the next check runs every step.
- Axonn's loop, the same (`packages/gatehouse/lib/gatehouse/gates.ex`).
  Cost: the same.
  Escape hatch: the same.
