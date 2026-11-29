## Why

On 2026-11-28 and 2026-11-29 runs on the 217 loop host and on the Mac stopped on the host, not on
the work:

- `gatehouse_install_phoenix_settings_test` failed only on 217: the `phx_new` archive was absent,
  because `lagrange_phx_new_version` defaults to `""` and the loop account's row names none
  (`packages/lagrange_host/priv/ansible/roles/toolchain/defaults/main.yml:14`). It was installed by hand.
- A Mac `mix prepush` outside `mise exec` stopped at once with exit 75 on its preflight (erlang,
  node and jq differ from `mise.toml`), though `mise` was installed and holds every pin.
- After 343 new commits, the first `mix deps.get` in `~/loops/axonn` read the old Lagrange
  `mix.exs` and rewrote `ex_sandbox` to an older version in `mix.lock`; a second run resolved it.
- 217 has 16 cores and 31 GB, its load stays near 8, and it runs one heavy seat
  (`GATEHOUSE_HOST_HEAVY_RUNS=1`) and three slots per product: landings queue for the one seat
  (up to 2.5 h behind an Axonn ci gate).

## What Changes

- (`loop-host/FR-1547`) The toolchain role installs `phx_new` at the Phoenix version of the
  product's `mix.lock` when the row names none.
- (`loop-host/FR-1548`) A gate whose preflight finds only `mise.toml` pin gaps that an installed
  `mise` satisfies reruns itself under `mise exec` once, instead of exiting 75.
- (`loop-host/FR-1549`) The loop's dependency refresh runs `mix deps.get` again when the first run
  changed `mix.lock`, until the lock is stable (at most three runs).
- (`loop-host/FR-1550`) The host row of 217 runs two heavy seats and four slots per product, with
  the memory bound of each heavy run unchanged; the converge measures one day of peaks and records
  them in the row.

## Impact

`packages/lagrange_host/priv/ansible/roles/toolchain/`, `roles/loop_host/` (heavy queue, profile),
`packages/gatehouse/lib/gatehouse/preflight.ex`, the loop's deps refresh, with tests; the 217 row.

Operator 2026-11-29: «Применяй все предложения, я согласен» (the orchestrator's report proposed it).
