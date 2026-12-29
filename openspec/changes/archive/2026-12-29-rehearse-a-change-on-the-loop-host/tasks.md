## 1. The local check

- [x] 1.1 Write `coding-loop/FR-474/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/rehearse_preflight_test.exs` with a scripted agent and a database missing a column; both red on the base, which fails minutes in. Then add the probe of design D1, reusing `auth_status/1` of `batch-the-tasks-that-need-a-signed-in-cli`. Verify S1 and S2 and `preflight_test.exs`. Oracle: a probe that checks only the sign-in passes S1 and fails S2. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- `rehearsal/2` dropped the schema probe and checked only the sign-in
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearse_preflight_test.exs:65 -- "a rehearsal database missing a column of items stops a local rehearsal, naming it"

## 2. The host file

- [x] 2.1 Write the role test for `lagrange-rehearse` first in `packages/lagrange_host/test/`; red while the role has no such file. Then add the file and its unit wrapper (design D2) to `loop_host`. Verify the role test and that no step remains outside a role. Oracle: a file that runs without the environment file fails the sign-in assertion, and a unit with the environment file but without the loop unit's `Environment` fails the `PATH` assertion. {tokens: 40000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse -- the unit got the loop unit's `Environment=` lines and not its `EnvironmentFile=` lines
  Caught-by: packages/lagrange_host/test/loop_host_rehearse_test.exs:149 -- "a lane is rehearsed in the loop unit's environment and gains one commit of the record"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse -- the unit got the loop unit's `EnvironmentFile=` lines and not its `Environment=` lines
  Caught-by: packages/lagrange_host/test/loop_host_rehearse_test.exs:149 -- "a lane is rehearsed in the loop unit's environment and gains one commit of the record"

## 3. The command

- [x] 3.1 After 1.1 and 2.1, write `coding-loop/FR-473/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/rehearse_on_host_test.exs` with a local bare mirror and a stubbed host; red on the base, which has no `--on`. Then add `--on HOST` (design D3, D4). Verify S1 and S2. Oracle: pushing to main instead of the lane fails S2. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearse_on_host.ex -- the push sent the lane to `refs/heads/main` instead of the lane's own ref
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearse_on_host_test.exs:110 -- "the host mirror's main stays put, converged or not, and a red rehearsal is its status"

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate rehearse-a-change-on-the-loop-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
