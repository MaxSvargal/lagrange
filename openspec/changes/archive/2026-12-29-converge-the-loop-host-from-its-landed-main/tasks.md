## 1. The host (target: a landed role change is installed with nobody acting)

- [x] 1.1 Write `deployment/FR-12260/S1` to `S5` in `packages/lagrange_host/test/loop_host_self_converge_test.exs` over real git repositories and a stubbed `uvx`, and `files/lagrange-self-converge` of design D2 to D4. Oracle: the argv and the role file the stub reads, and the rows `lagrange-verdict` writes. {tokens: 40000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge -- ask only that the commit exists, not that main holds it; the same for the ancestry; always play; count a failed play as done; take one request a run.
  Caught-by: packages/lagrange_host/test/loop_host_self_converge_test.exs -- S3, S3, S2, S4, S1 with S3 and S4, five runs on 2026-12-28.
- [x] 1.2 After 1.1, write `deployment/FR-12260/S6` and `deployment/FR-12261/S1`, `S2` over the real tasks (`:local_play`), then `tasks/self_converge.yml`, its defaults, the units and the lines of `post-receive.j2` and `tasks/mirrors.yml`. Oracle: the files on the fixture host and the request after a real push. {after: 1.1} {tokens: 30000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/self_converge.yml -- unpack the play with the `unarchive` module, which fails on a play directory whose name holds a comma.
  Caught-by: packages/lagrange_host/test/loop_host_self_converge_test.exs -- S1 of `deployment/FR-12261` and S6 of `deployment/FR-12260`, red before the fix on 2026-12-28.

## 2. Gates and the live proof

- [x] 2.1 Run `mix openspec.check` and `mix gatehouse.openspec.ids`. Verify each exits 0. {after: 1.2} {no-behavior: gate runs} {tokens: 5000} {tier: gate}
  Done 2026-12-29: `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check converge-the-loop-host-from-its-landed-main` exit 0.
- [x] 2.2 Name the `lagrange` mirror in the host repository of 178, converge it once, and land a commit that changes a role. Verify: `/etc/lagrange/lagrange-source` names the landed commit with nobody acting, and the verdict stream holds its green `converge` row. {after: 2.1} {no-behavior: live proof on the host} {tokens: 10000} {tier: standard}
  Done 2026-12-29: 7fca976346 with the changed files of the role `loop_host` landed and rolled out with nobody acting; its `converge` row in the verdict stream is green, as are those of 389c2454a3 and c212b4532c. `/etc/lagrange/lagrange-source` names c212b4532c, the landed main.
