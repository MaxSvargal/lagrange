The lines run in this order, one at a time, because each builds on the last: the probe can change the design, line 3 is the oracle for later lines, and lines 5 to 8 need the variables and ledger from line 4. One heavy run at a time. Only line 13 runs the full `cohost` scenario, and the lines before it run the steps they name. This change holds what a guest needs to boot, serve through Caddy, hold its own database on the shared cluster and deploy while the owner keeps serving. The budget, each product's dump generations, drills, in-place restore and escrow, removal, the contract integer, the after-reload hook, the build slice and lock, `pg-upgrade.sh`'s order, the watch lists and the target runbook moved to `harden-the-shared-host` with their scenarios.

## 1. Real-kernel probe

- [x] 1.1 On a throwaway Ubuntu 24.04 VM, never the shared host, load two profiles attaching `/usr/bin/unshare` under `kernel.apparmor_restrict_unprivileged_userns=1` and record what `unshare --user --map-auto --map-root-user` does for each account, with `dmesg`, then record the same with the owner's profile alone and a guest's account; oracle: `design.md`'s "Probe result" holds both outputs, and if the second fails the design moves to a machine-named profile and is revised before line 2.

## 2. The serving link

- [x] 2.1 Find why `storage: The serving link goes through the deployed directory` reports a change on each run, seen in rehearsal logs 41 to 44, and fix it or show the stand-in caused it; oracle: a second converge of one product in the `cohost` scenario reports `changed=0`, because `default` installs no release.

## 3. Scenario skeleton and its oracles

- [x] 3.1 Add `molecule/cohost/` with `converge.yml` running each step by `ansible-playbook` from its own tree, and `test/host_cohost_molecule_test.exs`, whose `LagrangeHost.Molecule.run` takes its turn on the machine; oracle: a single-product step passes from each of two role trees.
- [x] 3.2 Add the owner probe as a transient unit, and collect its log after the last step; verify `deployment/FR-209/S1`; oracle: zero non-2xx lines, and a control run with a forced Caddy restart turns it red once.
- [x] 3.3 Add the snapshot of `/etc`, `/usr/local/bin`, `/usr/local/sbin`, `/opt/pipx`, `/var/lib/garage/.*`, `dpkg-query -W`, `nft list ruleset` and the loaded profile list; verify `deployment/FR-202/S2`; oracle: a deliberately added guest write to `/usr/local/bin` and to `/etc/garage.toml` each turns it red once.
- [x] 3.4 Capture process ids before the first step and compare after the last; verify `deployment/FR-209/S2`; oracle: `MainPID` and `ActiveEnterTimestampMonotonic` for each named unit, and a forced restart turns it red once.

## 4. Ledger, guards and lock

- [x] 4.1 Read `lagrange_host_guests` and `lagrange_host_owner`, derive `lagrange_host_guest`, and add both to the manifest's scope; oracle: `role_scope_test.exs` passes.
- [x] 4.2 Create the guest's accounts, subordinate ids and slice drop-ins from its row with `accounts/tasks/account.yml`, with `subid_start` on the owner's row and `rootless_sandbox.yml:2-10` gated off for a guest; verify `deployment/FR-202/S1`; oracle: `getent`, `/etc/subuid` and `systemctl show` for the guest before it has run, with no `getent` filter left in the firewall role.
- [x] 4.3 Write the ledger atomically as the owner's last post-task, holding only the fields in `design.md`; verify `deployment/FR-202/S1`, `deployment/FR-202/S11`; oracle: the scenario compares each row with the inventory, and a forced failure before the last step leaves the old file and the guest refusing.
- [x] 4.4 Add the guest's pre-task, which reads the ledger and refuses; verify `deployment/FR-202/S3`, `deployment/FR-202/S4`, `deployment/FR-202/S5`; oracle: local `ansible-playbook` refusal tests in `test/host_cohost_test.exs`, each naming the difference.
- [x] 4.5 Make the owner count only its inventory and the guest count the ledger in `foreign_products.yml`, refuse a retiring owner with a guest, and refuse a guest naming a removal; verify `deployment/FR-202/S6`, `deployment/FR-202/S7`, `deployment/FR-202/S9`, `deployment/FR-202/S10`; oracle: refusal tests in both directions, and `ghost` still refuses from a guest.
- [x] 4.6 Take and release the converge lock with either variable set, and skip it under `--check`; verify `deployment/FR-202/S12`; oracle: a second converge refuses at once naming the holder, the task reports no change, and the drift `--check` passes while the lock is held.

## 5. Ports and port mappers

- [x] 5.1 Add optional `epmd_port` to the product row, default 4369, and `epmd -port` to `product-epmd.service.j2`; oracle: a single product's rendered unit holds the same bytes as before, and a test renders the port on a row that sets it.
- [x] 5.2 Put `ERL_EPMD_PORT` in `slot.env.j2` when the port is not 4369; verify `deployment/FR-206/S1`; oracle: `slot_env` test covers both cases, and `git grep -nE '\b(rpc|remote|eval)\b' packages/lagrange_host/priv` names no call that skips the env.
- [x] 5.3 Make the read-back and `pkill` at `release_env.yml:198` read the product's port and kill the offending pid; verify `deployment/FR-206/S7`; oracle: `release_env_task_test.exs`.
- [x] 5.4 Group the firewall template's port mapper rule by port; verify `deployment/FR-206/S3`, `deployment/FR-206/S9`; oracle: a one-inventory render holds the same bytes as before, and `molecule/products/verify.yml` does not change.
- [x] 5.5 Widen `port_overlap/2` to slot ranges, dist, epmd and reserved ports including 4009, across `lagrange_products`, `lagrange_host_guests` and a resolved default slot table; verify `deployment/FR-206/S5`, `deployment/FR-206/S6`; oracle: a `stream_data` property in `test/host_cohost_test.exs`, where any generated overlap refuses naming both claimants and disjoint claims pass.
- [x] 5.6 Repeat the check in the guest's pre-task against the ledger's ports; verify `deployment/FR-206/S10`; oracle: a refusal test naming both claimants.
- [x] 5.7 Run a real `erl` node per product under its own cookie from the apt package, with `epmd.socket` disabled, reading each mapper as its product's account because the firewall drops root; verify `deployment/FR-206/S1`, `deployment/FR-206/S2`, `deployment/FR-206/S4`; oracle: `epmd -names` per port and `net_adm:ping` results.
- [x] 5.8 Run `rpc` from a stand-in release on the guest's port mapper port; verify `deployment/FR-206/S8`; oracle: the call returns the node's name, and the same call with `ERL_EPMD_PORT` unset fails.

## 6. Role gating

One role per commit, each with the snapshot from 3.3 as its oracle, and each leaving a regenerated single-product `site.yml` with an empty `git diff`.

- [x] 6.1 Gate each machine role's own tasks on `lagrange_host_guest`, so the generated `site.yml` keeps its bytes; verify `deployment/FR-202/S2`; oracle: the snapshot passes for what is gated so far.
- [x] 6.2 Set `lagrange_aa_profile_files: []` for a guest with its read-back as its own account, and add the owner's refusal on two attaching files; verify `deployment/FR-202/S13`, `deployment/FR-202/S14`; oracle: the read-back's command in a render test, and a fixture directory with two attaching files refuses naming each.
- [x] 6.3 Give a guest `<p>-as` and `<p>-status` under its own names with its own `lagrange_mise_data`, and apply no mise pin or hold from it; verify `deployment/FR-202/S15`; oracle: `lagrange_as_test.exs`, `lagrange_status_test.exs`, an overlay with a different mise pin leaving the installed version, and a guest's own Erlang under its own data directory. The `mise_pin` guest play takes its pin from the versions `apt-cache madison mise` serves other than the installed one, so it assumes the repository serves at least two; with one, `first` is undefined and the play fails before it tests the guest, and it then needs a fixed second version or a skip that says why.
- [x] 6.4 Give a guest `<p>-drift` with no `pipx` install of `ansible-core`; verify `deployment/FR-202/S15`; oracle: an overlay with a different ansible pin leaves `/opt/pipx` and `/usr/local/bin/ansible-playbook` unchanged.
- [x] 6.5 Rename a guest's Garage stamps to `.provisioned-<p>` and `.bucket-rules-<p>`, gate the layout step, and keep the owner's names; oracle: the guest's bucket provisions beside an owner's stamp, and the snapshot shows no owner stamp moved.
- [x] 6.6 Gate `/etc/lagrange/production-host` at `marker.yml:25-31`, `lagrange_hardening_dropins: []`, and `lagrange-drift.service.d/50-alert-ping.conf` for a guest; oracle: the snapshot.
- [x] 6.8 Run `platform_db.yml` for a guest over loopback and skip cluster and preflight tasks, refuse a guest that sets the tenant pool or a tenants cluster, and render its env with no pooler variables; verify `deployment/FR-204/S1`, `deployment/FR-204/S2`, `deployment/FR-204/S3`, `deployment/FR-204/S4`; oracle: postmaster pid unchanged, no `conf.d/10-<guest>.conf`, the `products` matrix extended with passwords, and a slot journal with no mount failure from `ReadWritePaths`.
- [x] 6.10 Gate confinement's machine-owned writes for a guest, which are the sysctl drop-ins `99-<p>.conf` and `60-<p>-memory.conf`, the swap file, `/etc/tmpfiles.d/<p>-zswap.conf`, the `system.slice.d/10-memory.conf` and `postgresql@…/10-memory.conf` drop-ins and the `systemd-oomd` enable in `swap_and_oom.yml`, while keeping the guest's own `<p>.slice.d/20-memory.conf` and sandbox slice; verify `deployment/FR-202/S2`; oracle: a local `--check` converge as a guest reports these tasks skipped, and the snapshot from 3.3 shows `/etc/sysctl.d`, `/etc/tmpfiles.d` and `/etc/systemd/system` changed only in paths named for `shop`.
- [x] 6.11 Gate an extension's machine roles and its confinement parts for a guest, such as `media_programs` from `lagrange_model_access`, in the role so the generated `site.yml` keeps its bytes; verify `deployment/FR-202/S2`; oracle: a local `--check` converge of the extension's role as a guest reports its machine tasks skipped, and the snapshot's package list and `/usr/local/bin` are unchanged with the extension registered.
- [x] 6.12 Gate `accounts/tasks/proc_hidepid.yml` for a guest, which edits `/etc/fstab`, the process-visibility group and the `/proc` mount; verify `deployment/FR-202/S2`; oracle: a local `--check` converge as a guest reports it skipped, and the snapshot shows `/etc/fstab` and `/etc/group` unchanged apart from the guest's own accounts.
- [x] 6.13 Import `confinement`, `toolchain` and `drift` in `molecule/cohost/steps/guest.yml` in the generated site's order, so the scenario's guest runs every gated role; verify `deployment/FR-202/S2`, `deployment/FR-202/S15`; oracle: the `cohost` snapshot passes with these roles in the guest step, `shop-as`, `shop-status` and `shop-drift.timer` exist, and `/opt/pipx` and `/usr/local/bin/ansible-playbook` are unchanged.
- [x] 6.14 Gate the `backups` role off for a guest in `backups/tasks/main.yml`, so a guest writes no stanza, dump, timer, slice or backup secret while `harden-the-shared-host` builds its own form; oracle: a local `--check` converge as a guest reports every task of the role skipped, and the owner's render is unchanged.
- [x] 6.15 Confirm a single-product host changes nothing; verify `deployment/FR-202/S8`; oracle: the `default` and `products` scenarios' steps stay green, and the rendered files match the previous ref's.
  Evidence: 2026-11-15 on aaee19efb, `products` passed (`host_products_molecule_test.exs`, 185 s) with a new FR-202/S8 verify play, no `/etc/lagrange/host.json` and nothing in the `lagrange-converge` journal; `mix host.rehearse default` passed converge, idempotence and verify. The rendered single-product files are held byte for byte by the 5.1 and 5.4 render tests (`host_cohost_test.exs`, "the default port renders the unit a single product has today", "two products of one inventory share one rule"), not by a diff against an older ref, because roles changed by other changes since 2026-11-04 would differ for reasons outside this one.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/tasks/host_ledger_write.yml -- the `when: lagrange_host_allocation is defined` guard removed; converge_lock.yml -- `lagrange_host_cohosted | bool` replaced by `true`
  Caught-by: packages/lagrange_host/test/host_cohost_test.exs -- "a declaration with no allocation writes none" and "a product with neither variable takes no lock" (FR-202/S8, 2 of 2 failed)

## 7. Helper, build and deploy

- [x] 7.1 Move `LAGRANGE_AS_PATH` to `/etc/<product>/accounts.env` through `accounts.env.j2`, read it in `deploy.sh` before the `[ -x "$AS" ]` check, and retire the client setting; verify `deployment/FR-209/S7`; oracle: a stand-in build records the guest's Erlang with no client setting.
- [x] 7.2 Take the status reader in `LagrangeHost.host_command/2` from config, and match it in sudoers; verify `deployment/FR-209/S7`; oracle: a `host_command` test, and `mix host.status` reports the guest in the scenario.
- [x] 7.4 Stop a guest's first converge at the missing release, then complete it after `mix host.deploy --no-start`; verify `deployment/FR-209/S3`; oracle: the named read-back fails the first run and the next step passes.

## 8. Edge

- [x] 8.1 Widen the `caddy_sites.yml` loop to guest rows, leave a guest out of the `caddy` group, and drop `reload caddy.service` from its sudoers; verify `deployment/FR-203/S1`, `deployment/FR-203/S2`, `deployment/FR-203/S3`; oracle: Caddy's main pid is unchanged, an invalid row fails before any reload with Caddy still serving, and `id`, a socket connection and `sudo -n` as the guest's accounts all refuse.
- [x] 8.2 With guests listed, drop `After`, `Wants` and `ExecStartPre` from the drop-in, skip the gates at `caddy.yml:50-60`, `:126-132` and `:223-227`, and reload at `:151-158` whenever Caddy is active and validated; verify `deployment/FR-203/S4`, `deployment/FR-203/S5`; oracle: with a listener that accepts and never answers, a Caddy restart answers for the guest at once and 502 for the owner, and a Caddy package bump ends with Caddy running.

## 13. Final run and target

- [x] 13.1 Grade a second converge of each product; verify `deployment/FR-209/S5`; oracle: `changed=0` on both.
  Evidence: the `cohost` scenario's "A second converge of each changes nothing" play runs `owner-again` and `guest-again` with `unchanged: true`, which `step.yml` asserts as `changed=0 `; `host_cohost_molecule_test.exs` now names `deployment/FR-209/S5`, and the 13.2 run passed it. No behaviour changed: the grade existed, the subject tag was missing.
- [x] 13.2 Run the full `cohost` scenario once on the final head and archive the log; oracle: one pass, and one heavy run at a time.
  Evidence: `evidence/cohost-2026-11-15.txt`, one pass, 1752.6 s including the wait, after the run waited its heavy-run turn behind another lane's `loop_host` scenario.
