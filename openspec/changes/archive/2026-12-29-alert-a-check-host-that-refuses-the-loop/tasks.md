## 1. The probe and the alert (`coding-loop/FR-2169`)

- [x] 1.1 Write `coding-loop/FR-2169/S1` (collector half) and `S2` in `packages/lagrange_host/test/loop_host_health_test.exs` with a stand-in ssh; then let `lagrange-health-units` probe each host of `LAGRANGE_MIX_HOST`, classify ssh's stderr and exit, and rewrite `checkhost-HOST.txt` with the streak carried from the previous file. Add `lagrange_health_checkhost_refusals: 3` to the role defaults and its service environment. {tokens: 20000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- reset the count on every run; classify every 255 as `unreachable`.
  Caught-by: packages/lagrange_host/test/loop_host_health_test.exs -- `coding-loop/FR-2169/S1` (count stays 1; class not `publickey`).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_health_test.exs` green.
- [x] 1.2 Write `coding-loop/FR-2169/S1` (pass half), `S2` and `S3` in `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs`; then add `checkhost/2` to `Lagrange.Loop.HealthPass.Units`, mark its finding for the person channel, and leave check host scopes out of `unread/1`. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- raise at a count of 1; keep the `unread-HOST` finding for a check host.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs -- `coding-loop/FR-2169/S1` (a finding after the first run) and `coding-loop/FR-2169/S3` (`health:unread:gate@130.0.0.1` raised).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/health_pass_test.exs` green.

## 2. Gates and the hosts

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate alert-a-check-host-that-refuses-the-loop --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000}
- [x] 2.2 {needs: person} {no-behavior: a converge} After landing, converge the loop hosts' `health` tag. Verify `checkhost-*.txt` appears in the collector directory of 217. {after: 1.2} {tokens: 3000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
