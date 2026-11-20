## Why

On 2026-11-09 the dev server's proof of `2538d695` went red: nine converge tests of `packages/lagrange_host/test/loop_host_checkouts_test.exs` and `loop_host_prepush_test.exs` hit ExUnit's 60 s timeout inside `ansible-playbook`, while a loop coder session on the same 16-core host ran `mix gatehouse.flake ... --load 2`, 32 busy loops. The `lagrange-prepush-<sha>` unit shares the loop owner's user manager with the loop's units and attended runs at equal weight, so `green` lags or goes red for reasons outside the tree. On 2026-11-10 one BEAM process grew to 41 GB on the owner's Mac; on the loop host nothing stops such a runaway from taking the machine.

## What Changes

- **The proof runs in its own slice, weighted ten to one** (`deployment/FR-294`). The `loop_host` role writes the owner's user unit `prepush.slice` with `CPUWeight=1000` and `IOWeight=1000`, and `lagrange-prepush` starts its unit with `--slice=prepush.slice`.
- **The loop's work keeps `app.slice`, at the default weight.** The user manager places the loop units and attended `systemd-run --user` runs there; the role's drop-in `app.slice.d/10-lagrange.conf` states `CPUWeight=100` and `IOWeight=100`. Synthetic load from `mix gatehouse.flake --load` runs inside the session that starts it, so it shares that slice's weight and `Gatehouse.Tests.Load` does not change (design D3).
- **Both slices get a memory ceiling.** `MemoryHigh` and `MemoryMax` from role defaults: the proof's fits the most test lanes the gate's budget runs on the host, whether one seat proves or two, the loop's leaves the machine to the system and the proof when a process runs away (design D4).

## Non-Goals

- Raising any test timeout.
- A tenant's loop slice, its quota and its share of the machine: `budget-each-loops-machine-share` (`deployment/FR-241`).
- The containers a prepush starts on the rootless engine: they live in the engine's own scopes, under neither slice.
- A VM-wide memory watchdog inside the BEAM: the `vm-memory` lane. This change is the OS backstop and touches no BEAM code.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-294`.

## Impact

- `packages/lagrange_host`: the `loop_host` role's `tasks/slices.yml`, `tasks/account.yml`, `templates/prepush.slice.j2`, `templates/app.slice-10-lagrange.conf.j2`, the memory defaults in `defaults/main.yml`, and `files/lagrange-prepush`.
- `packages/lagrange_host/test/loop_host_prepush_test.exs`: the `systemd-run` stub records `--slice`.

## Assumptions

- The loop host runs Ubuntu 24.04 (systemd 255), whose `user@.service` delegates the `cpu`, `memory` and `pids` controllers, and whose user manager places a unit without `Slice=` in `app.slice`, as `lagrange_hosting`'s `builder_storage` role already relies on for sandbox scopes.
