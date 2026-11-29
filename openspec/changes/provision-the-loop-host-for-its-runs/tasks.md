## 1. Toolchain

- [ ] 1.1 (`loop-host/FR-1547`) The toolchain role takes the `phx_new` version from the product's `mix.lock` when `lagrange_phx_new_version` is empty. Test: a role render with an empty version and a lock naming Phoenix.
- [ ] 1.2 (`loop-host/FR-1548`) A preflight with only pin gaps that `mise` satisfies reruns the gate under `mise exec` once. Test: a stubbed `mise` holding the pins.
- [ ] 1.3 (`loop-host/FR-1549`) The deps refresh reruns `mix deps.get` while `mix.lock` changed, at most three runs. Test: a lock that changes on the first run only.

## 2. Capacity

- [ ] 2.1 (`loop-host/FR-1550`) The 217 row sets two heavy seats and four slots per product; converge it and record a day of memory peaks in the row. Test: the role render of the row.
