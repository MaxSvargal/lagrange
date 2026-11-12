## Why

On 2026-11-11 `mix host.converge` on the dev server failed at `base : Base packages are installed` with "Failed to update apt cache after 5 retries": `*.ubuntu.com` no longer resolved there, so the `security.ubuntu.com` source could not be refreshed. Every base package was already installed. The whole converge, and the loop environment row it should have written, stopped on a refresh the platform could tolerate. The user rule is to record such a defect where the next stage sees it and go on.

## What Changes

- Every apt task in the `lagrange_host` roles that passed `update_cache: true` (`base`, `wireguard`, `databases`, `loop_host`, `platform`, `toolchain`) refreshes the index in a task of its own that does not fail the run, followed by a task that prints a warning naming the failed refresh. The install task runs without `update_cache`. `cache_valid_time` stays on the refreshes that had it.
- A package that is still missing after a failed refresh keeps failing the install task as before.

## Non-Goals

- Retrying, mirror fallback or changing sources.

## Capabilities

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-306`, an apt source that does not answer warns and does not stop the converge.

## Impact

- `packages/lagrange_host/priv/ansible/roles/{base,wireguard,databases,loop_host,platform,toolchain}/tasks/`.
- `packages/lagrange_host/test/apt_refresh_test.exs`.
