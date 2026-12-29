## 1. The tag-scoped converge

- [x] 1.1 Write `deployment/FR-477/S1` first in `packages/lagrange_host/test/host_converge_tags_test.exs`; it is red on the base, where the dry run names no role. Then take `--tags` (and `--tags=`) in `mix host.converge`, hand it on and add the dry-run note naming the roles of the play whose tags it selects. Oracle: consuming `--tags` without handing it on fails S1's argument check. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/host_converge_tags_test.exs` green.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.converge.ex -- `Enum.flat_map(tags, &["--tags", &1])` dropped from the arguments
  Caught-by: packages/lagrange_host/test/host_converge_tags_test.exs -- deployment/FR-477/S1
- [x] 1.2 Write `deployment/FR-477/S2` in the same file as a `:local_play` case that lists the derived loop play through `LagrangeHost.LocalPlay.cmd/2`. Oracle: an `access` task moved behind an `include_tasks` without `apply: tags:` drops `Harden sshd` from the listing. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/host_converge_tags_test.exs` green.
  As built: committed with 1.1, one test file.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/access/tasks/main.yml -- `import_tasks: sshd.yml` made `include_tasks: sshd.yml`
  Caught-by: packages/lagrange_host/test/host_converge_tags_test.exs -- deployment/FR-477/S2

## 2. Gates

- [x] 2.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate converge-one-role-of-a-host-by-its-tag --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
