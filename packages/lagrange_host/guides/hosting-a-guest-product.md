# Hosting a guest product beside its owner

The steps that put Reelsberry on Axonn's host as a guest, from the
migration plan of `host-two-products-on-one-machine` (`deployment/FR-202`
to `deployment/FR-210`). Start only once Axonn is stable on the host. Each
step names its command and the check that must pass before the next one.
Steps marked **Operator** need a person.

Below, `axonn$` runs in Axonn's repository, `reelsberry$` in Reelsberry's,
and `host$` on the machine as root.

## 1. Build the change

Land the Lagrange change that carries the guest, and note the commit both
pins will take.

- Check: the commit is on Lagrange `main`, and `mix prepush` passed on it.

## 2. Axonn takes the pin, with no guest row

```sh
axonn$ mix lagrange.upgrade
axonn$ mix host.converge --check
axonn$ mix host.converge
```

- Check: the converge prints `host contract N` and changes no machine file
  the earlier converge wrote; `mix host.status` reports Axonn green.

## 3. Measure the budget

Under Axonn's normal load, a media job, a cutover with both slots, a setup
and a build:

```sh
host$ cat /sys/fs/cgroup/axonn.slice/memory.current /sys/fs/cgroup/axonn.slice/memory.peak
host$ runuser -u postgres -- psql -Atc "select datname, count(*) from pg_stat_activity group by 1"
host$ df -h /var/lib
host$ runuser -u postgres -- pgbackrest info
```

- Check: each row's `memory_min` and `db_connections` cover the measured
  peak, and `mix host.converge --check` passes the budget pre-tasks
  (`deployment/FR-205`). Set no limit before this step.

## 4. Read the reconciler switch

```sh
host$ grep LAGRANGE_CADDY_RECONCILER /etc/axonn/axonn.env
```

- Check: no line, `1` or `true` means a Caddy reload is followed by the
  route reconciler (`deployment/FR-203/S6`); `0` or `false` means runtime
  routes come back only on Axonn's next deploy.

## 5. Operator: DNS

Point `reelsberry.axonn.io` at the host.

- Check: `dig +short reelsberry.axonn.io` prints the host's address.

## 6. Axonn names its guest

Add Reelsberry's row to `lagrange_host_guests` with `memory_high` only, and
`ops/caddy/sites/reelsberry.caddy` with literal values and Reelsberry's own
health path. Run a probe of Axonn through the whole step.

```sh
axonn$ mix host.converge
axonn$ mix host.deploy
host$ cat /proc/$(systemctl show -p MainPID --value axonn@a.service)/attr/current
```

- Check: the probe log holds no non-2xx line; the deploy's new slot starts;
  `attr/current` reads `axonn-unshare (unconfined)`. A slot under the
  fallback profile also reports active, so read the label, not the state.

## 7. Reelsberry takes the pin and names its owner

```sh
reelsberry$ mix lagrange.upgrade
reelsberry$ mix host.escrow_init    # only when the repository has no escrow yet
```

Set `lagrange_host_owner: axonn` in Reelsberry's inventory.

- Check: `mix host.converge --check` raises no host contract refusal
  (`deployment/FR-210/S2`, `S3`); if it does, move the product it names.

## 8. Reelsberry converges and deploys

```sh
reelsberry$ mix host.converge          # stops at the read-back that names the missing release
reelsberry$ mix host.deploy --no-start
reelsberry$ mix host.converge
reelsberry$ mix host.deploy
```

- Check: `mix host.status` is green in both repositories, and
  `curl -fsS https://reelsberry.axonn.io/<health path>` answers 200.

## 9. Escrow from each repository

```sh
axonn$ mix host.converge --tags escrow
reelsberry$ mix host.converge --tags escrow
```

Commit each escrow file in its own repository.

- Check: each file decrypts with its own key alone, and its names match the
  design's escrow table (`deployment/FR-208`).

## 10. Before guest traffic counts

Check at the host what only the host can show, in this order:

1. Real ACME: `curl -vsS https://reelsberry.axonn.io/ -o /dev/null` shows a
   publicly trusted certificate for the name.
2. A real cutover beside the other: run `mix host.deploy` in both
   repositories at once. Check: both pass, one build waits for the other,
   and Axonn's probe log holds no non-2xx line (`deployment/FR-209/S8`).
3. A guest drill: `host$ systemctl start reelsberry-backup-restore-drill.service`.
   Check: `/var/lib/reelsberry/drill/last.json` reports a pass, and
   `axonn_prod` is untouched (`deployment/FR-207/S4`).
4. A guest in-place database restore:
   `host$ reelsberry-restore database --in-place` under Axonn's probe.
   Check: `reelsberry_prod` holds the chosen generation, Axonn's slot process
   ids are unchanged, and the probe log is clean (`deployment/FR-207/S8`).
5. A reboot: `host$ systemctl reboot`. Check: both products answer, both
   slot labels read as in step 6, and `mix host.status` is green in both
   repositories.

Guest traffic counts only after all five pass.

## 11. Set the hard ceiling

After a cutover ran under `memory_high`, add `memory_max` to each row from
the measured peak.

```sh
axonn$ mix host.converge
host$ systemctl show reelsberry.slice -p MemoryHigh -p MemoryMax
```

- Check: each slice shows its row's values, and the slots kept their process
  ids (`deployment/FR-205/S5`).

## Rollback

- Before step 8: drop Reelsberry's row and site from Axonn's repository and
  run `axonn$ mix host.converge`.
- From step 8 on: name `reelsberry` in Axonn's `lagrange_products_removed`
  and run `axonn$ mix host.converge`. It stops Reelsberry's units and timers
  and removes its site, firewall rows and ledger row; `reelsberry_prod` and
  `/var/lib/reelsberry` stay for a later move (`deployment/FR-209/S6`).
  Check: `systemctl list-units 'reelsberry*'` lists nothing active, and
  Axonn's probe log stays clean.
