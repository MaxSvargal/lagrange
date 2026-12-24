These lines were moved out of `host-two-products-on-one-machine` when it was cut to the boot path, and keep their oracles. The `cohost` scenario from that change is the heavy oracle throughout, one heavy run at a time.

## 1. Watchers and cluster restarts

- [x] 1.1 Read what a watcher does for an absent or unused unit, then narrow a guest's watch list to its own units, Caddy and the platform cluster; verify `deployment/FR-207/S13`; oracle: a render test on both sides, and the reading recorded in the parent `design.md`.
- [x] 1.2 Make `pg-upgrade.sh`'s `RESTART_ORDER` read the ledger, and restart the cluster from the owner's side with the guest serving; verify `deployment/FR-204/S5`; oracle: `pg_upgrade_scenario_test.exs` plus a render with a guest row, and the guest's slots keep their process ids and answer again.
  - The process-id oracle is a play in `molecule/cohost/verify.yml`: the owner restarts every `postgresql@*` cluster, the guest's database answers again, and `cohost-node@shop` keeps its process id and answers its ping. Written, not run in this lane.
- [x] 1.3 Give `lagrange_epmd_port` in `roles/platform/defaults/main.yml:5` the fallback `lagrange_slot_table` took at `:34` in 23db2b7e. With `lagrange_product_item` unset, it reads `epmd_port` from the product's own `lagrange_host_products` entry. Verify with renders in `host_cohost_test.exs` beside the port-mapper cases, for a guest whose entry sets `epmd_port: 4370`, rendered outside the per-product loop; oracle: on the current code that render gives 4369.

## 2. Build slice, build lock and cutover

- [x] 2.1 Write `<guest>-build.slice` in `platform` with the caps of `product-build.slice.j2`, add `/run/lagrange` by tmpfiles from the owner, and take a host-wide `flock` around the build when a ledger exists; verify `deployment/FR-209/S8`; oracle: two deploys at once run, the second build waits, the guest's build shows in its slice, and `deployment/FR-094/S5` still passes.
- [ ] 2.2 Cut a stand-in guest release over under the owner's probe; verify `deployment/FR-209/S1`, whose cutover line this task grades; oracle: zero non-2xx lines and the owner's process ids unchanged.

## 3. Edge

- [x] 3.1 Add `lagrange_caddy_after_reload` in `platform`, and set it in the hosting extension unless the owner's env says `0` or `false`; verify `deployment/FR-203/S6`; oracle: a route registered through the admin socket answers again after a reload with a stub command, and a hosting render test holds the real command.
- [ ] 3.2 Adapt the owner's Caddyfile with a guest's site; verify `deployment/FR-203/S7`; oracle: `caddy adapt` output holds the owner's tenant listener under `srv0`, and if it does not, `caddy_client.ex:38` reads the name and the parent `design.md` says so.
- [ ] 3.3 Add the owner's re-converge with a probe of the guest; verify `deployment/FR-209/S4`; oracle: zero non-2xx lines.

## 4. Budget

- [x] 4.1 Add every product's floor to the floors rule in `databases/preflight.yml`, and add the connections rule; verify `deployment/FR-205/S1`, `deployment/FR-205/S2`, `deployment/FR-205/S3`; oracle: local refusal tests with a too-small memory and too many connections, naming each product and number, and the design's numbers passing at 7168.
- [x] 4.2 Set `ALTER DATABASE <p>_prod CONNECTION LIMIT` in `platform_db.yml` with either variable, from the row or the ledger; verify `deployment/FR-205/S4`; oracle: the row's limit plus one fails for that product, the other's roles connect, and `postgres` still dumps.
- [x] 4.3 Write `MemoryHigh` from `memory_high` and `MemoryMax` from `memory_max` on product slices only with guests listed; verify `deployment/FR-205/S5`; oracle: `systemctl show` on each slice after each of two converges, slot process ids unchanged, and no change on a host with neither variable.
  - The live oracle is a play in `molecule/cohost/verify.yml`, written, not run in this lane: it renders the role's drop-in for `demo.slice` three times (neither variable, then a guest listed with `memory_high`, then with `memory_max` too), reads `systemctl show -p MemoryHigh -p MemoryMax` after each `daemon-reload`, and checks that a slot started in `demo.slice` keeps its process id. The cohost owner step runs no `swap_and_oom`, so the play applies the role's template directly rather than the role's task.

## 5. Backup, restore and escrow

- [x] 5.1 Replace the guest gate on `backups/tasks/main.yml` with the guest form: gate `pgbackrest.yml`, `tls_front.yml` and the physical units for a guest, and drop `PGBACKREST_CIPHER_PASS` from its list; verify `deployment/FR-207/S1`, `deployment/FR-208/S3`; oracle: `backups_scenario_render_test.exs` for a guest row, and the snapshot.
  - Orchestrator decision (a): `backups` joins the tenant play. `host.yml` runs the owner's form in the host play; `main.yml` runs the same `own.yml` for a guest alone, with its own secrets, bucket, key, restic repository and dumps, and no pgBackRest, TLS front, physical units, drill, WAL check, rehearsal or restore script (`lagrange_backup_machine_*`). The guest's drill and restore come with 5.5. Oracle written as renders in `host_cohost_test.exs` (`deployment/FR-207/S1`, `deployment/FR-208/S3`); not run in this lane. The `deployment/FR-202/S2` test "a guest runs no task of the backups role" and the `deployment/FR-227/S2` tenant-play role list are rewritten in their own commit with `Test-Rewrite:`.
- [x] 5.2 Add the step that puts each dump, including the before-setup dump, into the product's restic repository with either variable set; verify `deployment/FR-207/S3`, `deployment/FR-207/S12`; oracle: two timer runs give two `restic snapshots` entries under the product's key, one local file, `forget` keeps dump and file generations apart, and a host with neither variable has no such step.
  - The step sits in `<p>-product-dumps`, which both the timer and `<p>-backup-before-setup.service` run, behind `lagrange_backup_dump_generations` (a guest, or an owner with guests listed). After at least one dump it reads the product's restic environment, clears dead locks and backs up the dump directory; a run where every dump failed takes no snapshot. `files-prune`'s `forget` keeps restic's default grouping by host and paths, so dump and file generations stay apart. The oracle is written as local script runs with stub `restic` in `backup_before_setup_test.exs`, not run in this lane; the cohost scenario runs no `backups` role, so two real timer runs against Garage wait for a host run with 5.5.
- [x] 5.3 Run the single form of `product-files-snapshot.j2` with no tenant root and confirm it fails, then give it the skip; verify `deployment/FR-207/S9`; oracle: red before the fix, then exit 0 with the message in the log.
- [x] 5.4 Split `need_stopped` in `product-restore.j2` into own and machine units, with guests from the ledger; verify `deployment/FR-147/S1`, `deployment/FR-147/S2`, `deployment/FR-147/S3`, `deployment/FR-207/S6`; oracle: `restore_guard_test.exs` extended, where the cluster verb names `shop@a` and the files verb runs beside it.
- [ ] 5.5 Add a guest's drill from the restic-held dump under its own socket directory, render per-product calendars, a guest's from its row's `backup_drill_calendar` and the second Sunday when the row sets none, refuse before any unit is written a guest calendar that shares a calendar day with the owner's, and drop `cluster` from `<guest>-restore`; verify `deployment/FR-207/S4`, `deployment/FR-207/S5`, `deployment/FR-207/S11`; oracle: `last.json` under the guest with the local dump removed, `demo_prod` untouched, `systemd-analyze calendar` showing the first and second weeks, a guest row that sets `backup_drill_calendar` rendering that value in `<guest>-restore-drill`'s timer, and a row pair that shares a Sunday failing the converge before any unit is written. The overlap check is this change's own; the owner side needs none, since `deployment/FR-362` validates one calendar's grammar (SCR-003). {tier: standard}
- [ ] 5.6 Name the database in the owner's drill alert and the product in a guest's alert; verify `deployment/FR-207/S2`, `deployment/FR-207/S7`; oracle: `backups-scenario.sh` with a second database on the cluster and `pg_amcheck` on it in scratch, and a failing dump unit with the alert stub leaving the owner's timers unchanged. {tier: standard}
- [ ] 5.7 Confirm `<guest>-restore objects` restores from the guest's own crypt; verify `deployment/FR-207/S10`; oracle: a deleted object returns, and the owner's bucket listing is unchanged.
- [ ] 5.8 Grade a guest's and an owner's escrow from two repositories; verify `deployment/FR-208/S1`, `deployment/FR-208/S2`; oracle: decrypt each with its own key and compare names with the design's table.
- [ ] 5.9 Add `<p>-restore database`, and end this line with a guest's in-place restore under the owner's probe; verify `deployment/FR-207/S8`; oracle: `shop_prod` holds the chosen generation's row, a dump from just before it is in restic, `demo`'s slot process ids are unchanged, and the probe log is clean.

## 6. Removal

- [x] 6.1 Move the per-product stop list to patterns that cover epmd, timers, drift, watch and heartbeat, remove the site file and import and the firewall row, and take the ledger row out last; verify `deployment/FR-209/S6`; oracle: removal selects the guest under the owner's naming rule, units and timers are stopped, `shop_prod` and state remain, the alert stub stays silent afterwards, and the owner's probe is clean.
  - The cohost oracle is written, not run in this lane: `steps/owner.yml` now runs `platform/removed` as the generated site does, and the last plays of `verify.yml` converge the owner with `vars/owner_removed.yml` under a fresh probe, then check `stopped shop-epmd.service` in its log, no `shop` unit or timer active, enabled or failed, `shop_prod` and `/etc/shop` kept, the ledger without `shop`, and every probe sample 2xx. The scenario carries no `alerting` role, so the alert stub's silence is graded by the absence of any failed or running `shop` unit for a watcher to report.

## 7. Contract

- [x] 7.1 Add `lagrange_host_contract` to `roles.exs`'s `vars`, put it in the ledger, print it from the owner, and refuse in the guest's pre-task unless equal; verify `deployment/FR-210/S2`, `deployment/FR-210/S3`; oracle: refusal tests in both directions, each naming the product to move.
- [x] 7.2 Apply no service pin from a guest and print differences; verify `deployment/FR-210/S4`; oracle: an overlay with bogus `LAGRANGE_POSTGRES_APT`, `LAGRANGE_CADDY_APT`, Garage, mise and ansible pins leaves installed versions unchanged and prints each.
- [ ] 7.3 Run two different pins holding one contract, in either order; verify `deployment/FR-210/S1`; oracle: both orders pass and both products answer.

## 8. Runbook

- [x] 8.1 Write the target runbook from the parent design's migration plan; oracle: each step names its command and its check, and the reboot and in-place restore come before guest traffic counts.

Off-host copies stay outside these tasks as an accepted staging risk. The first task after that risk is lifted is to copy each product's `<p>-backups` and the pgBackRest repository to an off-host bucket under that product's own keys, and drill a restore from it on another machine.
