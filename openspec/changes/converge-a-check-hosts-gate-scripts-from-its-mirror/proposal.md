## Why

A loop host converges itself from the landed main of its mirror (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge:51`), but the tags of that converge were fixed to `base,loop_host`. Check host 130 takes the gate scripts alone, tag `lane_gate`, so it could not use the unit: its scripts moved only by an operator's command and stood for days behind the pin (`delivery:stamp:130`, 2026-12-29). The paths that make a converge due stood in two places, in that helper and in the stamp check (`packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex:186`).

## What Changes

- **`deployment/FR-12260` and `FR-12261`: the tags are a setting of the host.** `lagrange_loop_self_converge_tags`, by default `base,loop_host`. A check-only host sets `lane_gate` and gets the same helper and units.
- **`deployment/FR-12260`, `coding-loop/FR-12420`: one list of paths.** `priv/ansible/converge.paths` names what a converge writes. The helper reads it from the landed commit, the stamp check from its checkout.
- **`deployment/FR-12270`: a gate script is replaced by a rename.** The role does so today; a test now holds it, so a run in progress ends on the text it started with.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-12260`, `deployment/FR-12261` (modified), `deployment/FR-12270` (added).
- `coding-loop`: `coding-loop/FR-12420` (added).

## Non-Goals

- Setting it on a host: the inventory line and the one operator converge that installs the unit are the orchestrator's.
- Copying the helpers a running gate starts later: `design.md`, Risks.

## Metric

`hours_a_check_hosts_gate_scripts_stand_behind_the_pin`, baseline 72 or more on host 130 on 2026-12-29, target under 1. Read from the finding `delivery:stamp:130` of the health pass. Falsified if that finding comes back while the mirror of 130 holds the pin.

## Impact

- `packages/lagrange_host`: `lagrange-self-converge`, its unit, one default, `converge.paths`.
- `packages/lagrange_loop`: `Lagrange.Loop.HealthPass.Delivery`.
