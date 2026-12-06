---
status: draft
---

## Why

Owner, 2026-12-07 (translated): "Yes, take them all. Some already have specs; update them and take them into work."
This answers the orchestrator's 11 proposals to speed up precommit and automate the platform. This is the one about a
pin bump that a person fixed by hand.

The repairs the checks already name are at `packages/lagrange_engine/lib/lagrange/engine/flow/step_register.ex:42`; the measured facts are under `## Evidence`.

## Evidence

Axonn's pin bump to Lagrange `8a3898b98a`, 2026-12-07, went red on three steps a person fixed by hand, each with one
possible answer:

- `flow_steps`: six flows gone from the framework. The step prints "list it under `retired_flows:` in the product's
  pipeline registry" (`packages/lagrange_engine/lib/lagrange/engine/flow/step_register.ex:42`). The step already knows
  the names (`StepRegister.check/3`, `:24`) and the registry option (`registry.ex:9,49`).
- `framework_tier`: `openspec/internal-framework-references.ceiling` stayed at 253 while the count fell to 247. The
  verdict already prints the new value, "lower ... to 247" (`packages/gatehouse/lib/gatehouse/tier.ex:244`).
- Two `copies.exemptions` rows matched no copy. The check says "its copy is gone; delete the row"
  (`packages/gatehouse/lib/gatehouse/copies.ex:461`).
- `mix fix` runs a gate module's own repairs (`Gates.fix/2`, `packages/gatehouse/lib/gatehouse/gates.ex:1923`) and the
  tasks that packages ship in their `:gatehouse_fixes` (`verification/FR-1245`, `packages/gatehouse/lib/gatehouse/gates.ex:1948`; one use:
  `packages/lagrange_resource/mix.exs:44`), but none of these three. `mix lagrange.upgrade` runs `precommit` after its
  steps (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:510`) and does not run `mix fix` first.

### Open changes matched

- `close-the-ratchet-and-surface-follow-ups`, `drop-the-upgrade-steps-both-products-have-run`,
  `run-the-products-suites-in-the-canary`: mention `lagrange.upgrade` or `framework_tier`; none writes these three
  repairs. Cited, not edited.
- `verification/FR-1245` (approved): the shipped-fix mechanism this change uses. Cited, not edited.
- No draft matched `retired_flows`.

## What Changes

- **`verification/FR-9124`: `mix fix` lists a gone flow under `retired_flows:`.** `lagrange_engine` ships a fix task that
  writes each name the `flow_steps` step reports as gone into the product's registry module, once, in order.
- **`verification/FR-9129`: `mix fix` lowers a falling ceiling and drops exemption rows that match nothing.**
  `gatehouse` ships a fix that writes the count into `openspec/internal-framework-references.ceiling` when the count is
  lower (never when higher) and deletes each `copies.exemptions` row whose copy is gone.
- **`verification/FR-9130`: `mix lagrange.upgrade` runs `mix fix` before its `precommit`.** What it cannot repair stays
  in precommit's report.

## Non-Goals

- Raising a ceiling, or exempting a copy: those stay a person's decision.
- Reading an expired exemption row that still matches a copy: the row is kept and reported.

## Capabilities

### Modified Capabilities

- `verification`: `verification/FR-9124`, `FR-9129` and `FR-9130` (added).

## Consumers

- Axonn and Reelsberry: their next pin bump. Cost: three files may change in the bump commit. Escape hatch:
  `mix lagrange.upgrade` prints each file it changed; `git checkout` undoes one.

## Impact

- lagrange_engine: `mix.exs` env, a fix task, `registry.ex` reading. gatehouse: `tier.ex`, `copies.ex`, `mix.exs` env.
- lagrange_gen: `lib/mix/tasks/lagrange.upgrade.ex`.
