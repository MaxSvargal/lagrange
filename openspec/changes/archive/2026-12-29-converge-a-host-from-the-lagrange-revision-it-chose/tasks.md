## 1. The converge's revision

- [x] 1.1 Write `deployment/FR-474/S1` and `S2` first in `packages/lagrange_host/test/host_converge_source_test.exs`, with a scratch git checkout standing in for Lagrange; both are red on the base, where the converge prints no `lagrange` row. Then add `LagrangeHost.Source` (checkout, commit, ref, the lock's pin, the row, the extra variable) and use it in `mix host.converge`. Oracle: reading the pin from `mix.exs` text instead of `mix.lock` passes a branch name as a commit and fails S2. {tokens: 50000}
  Verify: `cd packages/lagrange_host && mix test test/host_converge_source_test.exs test/host_converge_admin_verified_test.exs` green.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/source.ex -- `pin/1` returning nil
  Caught-by: packages/lagrange_host/test/host_converge_source_test.exs -- deployment/FR-474/S2
- [x] 1.2 Write `deployment/FR-474/S3` first in `packages/lagrange_host/test/loop_host_source_record_test.exs` as a `:local_play` case against a scratch record path; it is red on the base without the task. Then add `roles/loop_host/tasks/source.yml`, tagged `always`, and the default `lagrange_loop_source_file`. Oracle: a task without `tags: [always]` writes nothing under `--tags access`. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_source_record_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/source.yml -- `tags: [always]` removed
  Caught-by: packages/lagrange_host/test/loop_host_source_record_test.exs -- deployment/FR-474/S3

## 2. A converge from a chosen ref

- [x] 2.1 Write `deployment/FR-475/S1` and `S2` first in `packages/lagrange_host/test/host_converge_lagrange_ref_test.exs`; both are red on the base, where `--lagrange` is handed to `ansible-playbook`. Then take `--lagrange REF` in `mix host.converge`. Oracle: a clone checked out at the branch name instead of its commit is reused after the branch moves and fails a second run of S1 at a new commit. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/host_converge_lagrange_ref_test.exs` green.
  As built: `--lagrange REF` resolves REF to a commit in the Lagrange checkout (fetching from origin when absent), clones it once per commit under `_build/lagrange/<commit>` and reruns `mix host.converge` there with `LAGRANGE_PATH` and `LAGRANGE_SOURCE_REF`.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/source.ex -- `Source.clone/3` checked the clone out without `--detach COMMIT`, leaving it at the checkout's default branch instead of the ref's commit.
  Caught-by: packages/lagrange_host/test/host_converge_lagrange_ref_test.exs -- deployment/FR-475/S1

## 3. The probe

- [x] 3.1 Write `deployment/FR-476/S1` and `S2` first in `packages/lagrange_host/test/host_probe_loop_source_test.exs`, running the probe script locally as `host_probe_loop_test.exs` does; both are red on the base. Then add the `source` spec to `LagrangeHost.LoopProbe` and `probe-loop.sh`. Oracle: comparing refs instead of commits calls a moved branch current. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/host_probe_loop_source_test.exs test/host_probe_loop_test.exs` green.
  As built: the owner's specs gain `source|RECORD|COMMIT|REF`; `probe-loop.sh` prints the `lagrange` row from the record's `commit`, `ref` and `tags` lines. `host_probe_loop_test.exs` seeds a current record for its ready host.
  Fault-injection: packages/lagrange_host/priv/bin/probe-loop.sh -- the `source` case comparing the record's ref with this repository's ref instead of the commits
  Caught-by: packages/lagrange_host/test/host_probe_loop_source_test.exs -- deployment/FR-476/S2

## 4. Gates

- [x] 4.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate converge-a-host-from-the-lagrange-revision-it-chose --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
