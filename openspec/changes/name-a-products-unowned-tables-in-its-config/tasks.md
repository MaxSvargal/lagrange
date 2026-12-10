## 1. Unowned tables from config (target: Purge.run/1 passes in a database without Axonn's table)

- [ ] 1.1 Write `tenancy/FR-042/S1` and `S2` first in the kernel's purge test, red on the base. Then make `Lagrange.Tenancy.Purge.unowned/0` read `Application.get_env(:lagrange, Lagrange.Tenancy, [])[:unowned_tables] || []` and drop the fixed list, and remove the `CREATE TABLE ... sandbox_availability_backfill` lines from the four tests the proposal names. Fault-injection plan: keep the fixed list; S1 then raises `undefined_table`. Second: delete without the tenant filter; S2 then loses the second organization's rows. {tokens: 40000}
  Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/tenancy` green.
