## Why

On 2026-11-10 a push of `main` at 07:34:45 rewrote `lagrange-green-request` in place, yet `lagrange-green.path` never started `lagrange-green.service`: the journal holds no entry for either unit, and the proof sat idle for 80 minutes until a person rewrote the file. Earlier pushes that day triggered. A single inotify event is the only thing that starts a proof, so a lost event stalls `green` and every loop that follows it.

## What Changes

- The loop_host play installs a `lagrange-green.timer` user unit for each prepush account, enabled, that starts `lagrange-green.service` every 10 minutes. The timer activates the service of the same name; no `Unit=` is needed.
- The proof itself is unchanged: `lagrange-green` already proves the mirror's `main` tip, and exits 0 without a proof when `green` equals or descends from it or the marker names it, so a timer run with nothing to prove costs a few git calls. A running service is never started twice.
- A retired account's `lagrange-green.timer` is disabled and stopped with its path unit.

## Non-Goals

- Changing the hook: it runs as the pushing user, without the user bus.
- Changing `lagrange-green` or the service's `ExecStart`.
- Retrying a failed main: the marker still stops a re-run until `main` moves or a person clears it.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/templates/lagrange-green.timer.j2`, `defaults/main.yml`, `tasks/prepush.yml`, `tasks/retire.yml`, `test/loop_host_green_retry_test.exs`; `docs/agents/gates.md`.
- Capability: `deployment`.

## Consumers

- Prepush accounts on the loop host: a tip with no verdict is proved within 10 minutes even when the path unit missed the request.
  Cost: one cheap no-op service run every 10 minutes per account.
  Escape hatch: `systemctl --user disable --now lagrange-green.timer`, or set `lagrange_loop_green_retry_schedule`.
