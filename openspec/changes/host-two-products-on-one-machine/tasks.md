Lines 1 to 6 run in parallel on one base, each in its own lane. Line 7 needs all of them. Line 1's firewall task and line 2's gate touch one role, so whichever lands second rebases.

## 1. Port mappers and port claims

- [ ] 1.1 Add optional `epmd_port` to the product row, default 4369, and `epmd -port` to `product-epmd.service.j2`; oracle: a single product's rendered unit holds the same bytes as before, and a test renders the port on a row that sets it.
- [ ] 1.2 Put `ERL_EPMD_PORT` in `slot.env.j2` when the port is not 4369; verify `deployment/FR-129/S1`; oracle: `slot_env` test covers both cases, and `git grep -nE '\b(rpc|remote|eval)\b' packages/lagrange_host/priv` names no call that skips the env.
- [ ] 1.3 Make the read-back and `pkill` in `release_env.yml` read the product's port and kill the offending pid; verify `deployment/FR-129/S7`; oracle: `release_env_task_test.exs`.
- [ ] 1.4 Change the firewall template to one rule per product with its epmd and dist ports, and move `products/verify.yml` and `products.yml` with it; verify `deployment/FR-129/S3`; oracle: the `products` scenario passes with `shop` on its own port.
- [ ] 1.5 Widen `port_overlap/2` to slot ranges, dist, epmd, scratch and reserved ports across `lagrange_products` and `lagrange_host_guests`; verify `deployment/FR-129/S5`; oracle: a `stream_data` property in `test/host_cohost_test.exs`, any generated overlap refuses naming both claimants.
- [ ] 1.6 Add the passing side of the same property; verify `deployment/FR-129/S6`; oracle: generated disjoint claims pass.

## 2. Ledger, gate and machine table

- [ ] 2.1 Read `lagrange_host_guests` and `lagrange_host_owner`, derive `lagrange_host_guest`, and add both to the manifest's scope; oracle: `role_scope_test.exs` passes.
- [ ] 2.2 Write the ledger from the owner's inventory; verify `deployment/FR-125/S1`; oracle: the scenario reads the JSON and compares each row with the inventory.
- [ ] 2.3 Create the guest's account, subordinate ids and slice drop-ins from its row with `accounts/tasks/account.yml`; verify `deployment/FR-125/S1`; oracle: `getent`, `/etc/subuid` and `systemctl show` for the guest before it has run, with no `getent` filter left in the firewall role.
- [ ] 2.4 Add the guest's pre-task, which reads the ledger and refuses; verify `deployment/FR-125/S3`, `deployment/FR-125/S4`; oracle: refusal blocks with no change, as in the `products` scenario.
- [ ] 2.5 Refuse a second owner and a retired owner with a guest; verify `deployment/FR-125/S5`, `deployment/FR-125/S6`; oracle: refusal blocks naming the other product.
- [ ] 2.6 Count ledger products as named in `foreign_products.yml`; verify `deployment/FR-125/S7`; oracle: `ghost` still refuses from a guest.
- [ ] 2.7 Gate machine roles in generated `site.yml` and each mixed role's owner path, one role per commit, with the prototype's split; verify `deployment/FR-125/S2`; oracle: `git diff` of a playbook regenerated for a single product is empty.
- [ ] 2.8 Give a guest `<p>-as`, `<p>-status` and `<p>-drift` under its own names, and `lagrange_hardening_dropins: []`; verify `deployment/FR-125/S2`; oracle: `lagrange_as_test.exs` and `lagrange_status_test.exs`, plus the `/etc` diff.
- [ ] 2.9 Add the owner's Caddyfile glob and a guest's `caddy_tenant.yml` under guest names, with restore on a failed validation; verify `deployment/FR-126/S1`, `deployment/FR-126/S2`; oracle: Caddy's main pid is unchanged, and a reload succeeds after the invalid-site block.
- [ ] 2.10 Leave a guest out of the `caddy` group; verify `deployment/FR-126/S3`; oracle: `id` and a socket connection as the guest's account.
- [ ] 2.11 Skip the owner's Caddy stop with guests listed and write `ExecStartPre=-` for the wait; verify `deployment/FR-126/S4`; oracle: with the owner's ready unit failed, restart Caddy and the guest's host name answers.
- [ ] 2.12 Confirm a single-product host changes nothing; verify `deployment/FR-125/S8`; oracle: the `default` and `products` scenarios stay green, and the rendered files match the previous ref's.

## 3. Budget

- [ ] 3.1 Add every product's floor to the existing floors rule in `databases/preflight.yml`; verify `deployment/FR-128/S1`, `deployment/FR-128/S2`; oracle: refusal block with a too-small memory override, naming each product and number.
- [ ] 3.2 Add the reach rule per tier; verify `deployment/FR-128/S3`; oracle: refusal block naming the tier, with the design's numbers passing at 7168.
- [ ] 3.3 Add the connections rule, and the guest's own pool check against its row; verify `deployment/FR-128/S4`, `deployment/FR-128/S5`; oracle: refusal blocks on each side.
- [ ] 3.4 Write `MemoryHigh` and `MemoryMax` on product slices only with guests listed; verify `deployment/FR-125/S8`; oracle: `systemctl show` on the guest's slice, and no change on a host with neither variable.

## 4. Database

- [ ] 4.1 Run `platform_db.yml` for a guest and skip cluster and preflight tasks; verify `deployment/FR-127/S2`; oracle: postmaster pid unchanged and no `conf.d/10-<guest>.conf`.
- [ ] 4.2 Assert the connect matrix across repositories over TCP and socket; verify `deployment/FR-127/S1`; oracle: the `products` matrix extended with passwords.
- [ ] 4.3 Render a guest's env with no pooler variables and confirm its slot starts with no `/run/<guest>-db`; verify `deployment/FR-127/S3`; oracle: the slot's journal shows no mount failure from `ReadWritePaths`.
- [ ] 4.4 Refuse a guest that sets the tenant pool or a tenants cluster; verify `deployment/FR-127/S4`; oracle: refusal block.
- [ ] 4.5 Make `pg-upgrade.sh`'s `RESTART_ORDER` read the ledger; oracle: `pg_upgrade_scenario_test.exs` plus a render with a guest row.

## 5. Backups and escrow

Starts once `lane/hostops-backup` has landed.

- [ ] 5.1 Gate `pgbackrest.yml`, `tls_front.yml` and the physical units for a guest, and drop `PGBACKREST_CIPHER_PASS` from its list; verify `deployment/FR-130/S1`, `deployment/FR-131/S3`; oracle: `backups_scenario_render_test.exs` for a guest row.
- [ ] 5.2 Add the owner's drill reading of the guest's database; verify `deployment/FR-130/S2`; oracle: `backups-scenario.sh` with a second database on the cluster, `pg_amcheck` on it in scratch.
- [ ] 5.3 Confirm dump, restic and object sync for a guest land in its own bucket; verify `deployment/FR-130/S3`; oracle: `restic snapshots` and bucket listings per key.
- [ ] 5.4 Add a guest's drill from its dump at its own port; verify `deployment/FR-130/S4`; oracle: `last.json` under the guest and `demo_prod` untouched.
- [ ] 5.5 Render per-product drill calendars; verify `deployment/FR-130/S5`; oracle: `systemd-analyze calendar` shows the first and second weeks.
- [ ] 5.6 Add guests' units to `lagrange_backup_platform_units`; verify `deployment/FR-130/S6`; oracle: the refusal in `<p>-restore` names `shop@a`.
- [ ] 5.7 Name the product in a guest's alert; verify `deployment/FR-130/S7`; oracle: a failing dump unit with the alert stub, and owner's timers unchanged.
- [ ] 5.8 Derive the escrow path once from the manifest for `escrow`, `drift` and `accounts`; verify `deployment/FR-131/S4`, `deployment/FR-131/S5`; oracle: the `escrow` scenario with two products, each file decrypts to its own names.
- [ ] 5.9 Grade a guest's and an owner's escrow from two repositories; verify `deployment/FR-131/S1`, `deployment/FR-131/S2`; oracle: decrypt each with its own key and compare names with the design's table.

## 6. Contract

- [ ] 6.1 Add `lagrange_host_contract`, `lagrange_host_supports_from` and `lagrange_host_oldest_guest_ref` to `roles.exs`'s `vars`; verify `deployment/FR-133/S7`; oracle: a test in `test/host_cohost_test.exs` reads the three and checks ancestry and the old ref's number with `git`.
- [ ] 6.2 Evaluate the rule on the guest's side before any change and record `/etc/<guest>/host-contract`; verify `deployment/FR-133/S2`; oracle: refusal block with a raised contract.
- [ ] 6.3 Evaluate it on the owner's side from recorded numbers; verify `deployment/FR-133/S3`, `deployment/FR-133/S4`; oracle: refusal blocks for both directions.
- [ ] 6.4 Apply no service pin from a guest and print differences; verify `deployment/FR-133/S5`; oracle: overlay with bogus `LAGRANGE_POSTGRES_APT` and `LAGRANGE_CADDY_APT`, installed versions unchanged.
- [ ] 6.5 Print both numbers and who moves first from `mix lagrange.upgrade`; verify `deployment/FR-133/S8`; oracle: the task's tests in `lagrange_gen`, and `--dry-run` output across a bump.

## 7. The scenario

Needs lines 1 to 6.

- [ ] 7.1 Add `molecule/cohost/` with `converge.yml` running each step by `ansible-playbook` from its own tree, and `test/host_cohost_molecule_test.exs` under `DockerDisk.one_at_a_time`; verify `deployment/FR-132/S3`; oracle: the first guest converge fails with the named read-back and the next step passes.
- [ ] 7.2 Add the owner probe as a transient unit, and collect its log after the last step; verify `deployment/FR-132/S1`; oracle: zero non-2xx lines, and a control run with a forced Caddy restart turns it red once.
- [ ] 7.3 Capture process ids before step 1 and compare after the last step; verify `deployment/FR-132/S2`; oracle: `MainPID` and `ActiveEnterTimestampMonotonic` for each named unit.
- [ ] 7.4 Add the machine path list and the `/etc` diff across a guest's converge; verify `deployment/FR-125/S2`; oracle: a deliberately added write to `/etc/garage.toml` from the guest's tree turns it red once.
- [ ] 7.5 Run a real `erl` node per product under its own cookie from the apt package, with `epmd.socket` disabled; verify `deployment/FR-129/S1`, `deployment/FR-129/S2`, `deployment/FR-129/S4`; oracle: `epmd -names` per port and `net_adm:ping` results.
- [ ] 7.6 Add the owner's re-converge with a probe of the guest; verify `deployment/FR-132/S4`; oracle: zero non-2xx lines.
- [ ] 7.7 Resolve the serving link change seen in rehearsal logs 41 to 44, then grade a second converge of each; verify `deployment/FR-132/S5`; oracle: `changed=0` on both.
- [ ] 7.8 Add guest removal; verify `deployment/FR-132/S6`; oracle: units stopped, site and firewall rows gone, `shop_prod` and state present, owner's probe clean.
- [ ] 7.9 Run the current tree as owner beside `git archive` of `lagrange_host_oldest_guest_ref` as guest, in both orders; verify `deployment/FR-133/S1`, `deployment/FR-133/S6`; oracle: the whole scenario passes, and a change to a ledger field without a contract bump turns it red once.
- [ ] 7.10 Run the full `cohost` scenario once on the final head and archive the log; oracle: one pass, and one heavy run at a time.
