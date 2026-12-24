## 1. The databases role keeps, upgrades and dumps the live cluster

One task: the four requirements share the test file, the dump script and `packages.yml`, so they land in one commit.

- [ ] 1.1 Write `deployment/FR-371/S1` to `S4`, `deployment/FR-372/S1` to `S4`, `deployment/FR-373/S1` to `S4` and `deployment/FR-374/S1` to `S3` first in `packages/lagrange_host/test/pg_live_cluster_test.exs` (local play with stub `pg_lsclusters`, `pg_dropcluster`, `pg_upgradecluster`, `dpkg-query`, `runuser`, `pg_dumpall`, `psql`, `initdb` and `pg_ctl`); FR-371/S1 is red on the base, where the package step drops the live `main`. Then add the before-install `stat`, `package_cluster.yml` (D1 to D3), `cluster_upgrade.yml` and the shared `upgrade.yml` (D4, D5), move `loop_upgrade.yml` onto `upgrade.yml`, add `files/lagrange-pg-dumps` with `package_dump.yml` imported before the apt task (D6), and its `--check`, the service and timer templates and `loop_dumps.yml` imported from `main.yml` when `lagrange_db_loop` (D6, D7). Verify the file and `packages/lagrange_host/test/loop_host_cluster_test.exs` with `--include local_play`. Oracle: the stub `pg_dropcluster` log is empty in FR-371/S1, S3 and S4 and holds one line in S2; FR-373/S1 finds one `0600` dump per running cluster in a `0700` directory before the install task; FR-374/S1 prints the restore check for four databases and leaves the scratch parent empty. {tokens: 260000} {tier: standard}
  Fault-injection: `package_cluster.yml` -- drop `not lagrange_pg_main_before.stat.exists` from `lagrange_pg_main_ours`; the live `main` is dropped.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "a default cluster that was there before the install is kept even when no cluster is named main and it holds nothing".
  Fault-injection: `package_cluster.yml` -- drop `not lagrange_pg_main_named` from the drop block's `when`.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "a default cluster this install made is kept when a named cluster is called main".
  Fault-injection: `package_cluster.yml` -- make the data assert always true.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "a default cluster this install made that holds a database fails the play and is not dropped", "a default cluster whose databases cannot be read fails the play and is not dropped".
  Fault-injection: `cluster_upgrade.yml` -- `when: false` on the `upgrade.yml` import.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "an older major of the same name that holds databases is upgraded, read back, and kept on manual".
  Fault-injection: `upgrade.yml` -- make the target-empty assert always true.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "on the loop port, a pinned-major cluster of the name that holds databases is not upgraded over".
  Fault-injection: `upgrade.yml` -- make the read-back assert always true.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "an upgrade that leaves a database behind fails the play naming it".
  Fault-injection: `package_dump.yml` -- compare with `==` instead of `!=`, so a change dumps nothing.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "a package that is not installed yet counts as a change".
  Fault-injection: `packages.yml` -- import `package_dump.yml` after the apt task.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "the dump runs before the install task".
  Fault-injection: `lagrange-pg-dumps` -- drop `status=1` on a failed dump.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "a dump that fails stops the play and leaves no partial file".
  Fault-injection: `lagrange-pg-dumps` -- prune from `keep + 2`.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "the newest three dumps of a cluster are kept".
  Fault-injection: `lagrange-pg-dumps` -- `if false` in place of the inventory comparison.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "a dump that restores without a database, or with fewer tables, fails naming it and is kept".
  Fault-injection: the service template without `--check`, and separately `main.yml` without the `loop_dumps.yml` import.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` -- "the loop host runs the checked daily dump from a persistent timer, keeping seven".

## 2. The loop_host role sets the turn limit

- [ ] 2.1 Write `deployment/FR-375/S1` and `S2` first in `packages/lagrange_host/test/loop_host_turns_test.exs` with a stub `mix` keeping the limit in a file; S1 is red on the base, where no task sets it. Then add `roles/loop_host/tasks/turns.yml` and import it at the end of `account.yml` (D8). Verify the file with `--include local_play`. Oracle: the stub database holds `32` after a converge from empty and the second converge reports `changed=0`. {tokens: 40000} {tier: standard}
  Fault-injection: `turns.yml` -- remove the read-and-compare, so every converge sets the limit.
  Caught-by: `packages/lagrange_host/test/loop_host_turns_test.exs` -- "a converge on an empty loop database leaves turns at the sum of the accounts' turns, and a second changes nothing".
  Fault-injection: `turns.yml` -- `first` in place of `sum`.
  Caught-by: `packages/lagrange_host/test/loop_host_turns_test.exs` -- "a converge on an empty loop database leaves turns at the sum of the accounts' turns, and a second changes nothing".
  Fault-injection: `account.yml` -- drop the `turns.yml` import.
  Caught-by: `packages/lagrange_host/test/loop_host_turns_test.exs` -- "every converge of the owner's account sets the limit, after the checkouts' setup".
  Fault-injection: `turns.yml` -- drop the `lagrange_turns_named` condition; `failed_when` on a non-zero exit.
  Caught-by: `packages/lagrange_host/test/loop_host_turns_test.exs` -- "with no row naming turns the limit is left as it is", "a database that cannot be reached is named in a warning and the converge goes on".

## 3. Gates and the host run

- [ ] 3.1 Run `mix gatehouse.openspec.id_next deployment --peek` and confirm `deployment/FR-371` to `FR-375` are this change's. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate keep-the-live-cluster --strict`. Verify each exits 0. {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 3.2 On the loop host, before landing: the Molecule tiers `loop_host`, `loop_host_adopt` and `default` of `lagrange_host`. After landing: converge the loop host, then check that `lagrange-pg-dumps.timer` is active, that `systemctl start lagrange-pg-dumps.service` passes its restore check, and that `mix lagrange.loop limits` prints `turns: 32`. Verify each. {tokens: 20000} {no-behavior: host runs; no logic} {tier: standard}
