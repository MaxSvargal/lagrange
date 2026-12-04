# Hosting a guest product beside its owner

The steps that put a guest product on its owner's host, from the
migration plan of `host-two-products-on-one-machine` (`deployment/FR-202`
to `deployment/FR-210`). Start only once the owner is stable on the host. Each
step names its command and the check that must pass before the next one.
Steps marked **Operator** need a person.

Below, `owner$` runs in the owner's repository, `guest$` in the guest's,
and `host$` on the machine as root; `<owner>` and `<guest>` stand for the
two products' names.

## 1. Build the change

Land the Lagrange change that carries the guest, and note the commit both
pins will take.

- Check: the commit is on Lagrange `main`, and `mix prepush` passed on it.

## 2. The owner takes the pin, with no guest row

```sh
owner$ mix lagrange.upgrade
owner$ mix host.converge --check
owner$ mix host.converge
```

- Check: the converge prints `host contract N` and changes no machine file
  the earlier converge wrote; `mix host.status` reports the owner green.

## 3. Measure the budget

Under the owner's normal load, a media job, a cutover with both slots, a setup
and a build:

```sh
host$ cat /sys/fs/cgroup/<owner>.slice/memory.current /sys/fs/cgroup/<owner>.slice/memory.peak
host$ runuser -u postgres -- psql -Atc "select datname, count(*) from pg_stat_activity group by 1"
host$ df -h /var/lib
host$ runuser -u postgres -- pgbackrest info
```

- Check: each row's `memory_min` and `db_connections` cover the measured
  peak, and `mix host.converge --check` passes the budget pre-tasks
  (`deployment/FR-205`). Set no limit before this step.

## 4. Read the reconciler switch

```sh
host$ grep LAGRANGE_CADDY_RECONCILER /etc/<owner>/<owner>.env
```

- Check: no line, `1` or `true` means a Caddy reload is followed by the
  route reconciler (`deployment/FR-203/S6`); `0` or `false` means runtime
  routes come back only on the owner's next deploy.

## 5. Operator: DNS

Point the guest's host name, `<guest>.<owner domain>`, at the host.

- Check: `dig +short <guest>.<owner domain>` prints the host's address.

## 6. The owner names its guest

Add the guest's row to `lagrange_host_guests` with `memory_high` only, and
`ops/caddy/sites/<guest>.caddy` with literal values and the guest's own
health path. Run a probe of the owner through the whole step.

```sh
owner$ mix host.converge
owner$ mix host.deploy
host$ cat /proc/$(systemctl show -p MainPID --value <owner>@a.service)/attr/current
```

- Check: the probe log holds no non-2xx line; the deploy's new slot starts;
  `attr/current` reads `<owner>-unshare (unconfined)`. A slot under the
  fallback profile also reports active, so read the label, not the state.

## 7. The guest takes the pin and names its owner

```sh
guest$ mix lagrange.upgrade
guest$ mix host.escrow_init    # only when the repository has no escrow yet
```

Set `lagrange_host_owner: <owner>` in the guest's inventory.

- Check: `mix host.converge --check` raises no host contract refusal
  (`deployment/FR-210/S2`, `S3`); if it does, move the product it names.

## 8. The guest converges and deploys

```sh
guest$ mix host.converge       # stops at the read-back that names the missing release
guest$ mix host.deploy --no-start
guest$ mix host.converge
guest$ mix host.deploy
```

- Check: `mix host.status` is green in both repositories, and
  `curl -fsS https://<guest>.<owner domain>/<health path>` answers 200.

## 9. Escrow from each repository

```sh
owner$ mix host.converge --tags escrow
guest$ mix host.converge --tags escrow
```

Commit each escrow file in its own repository.

- Check: each file decrypts with its own key alone, and its names match the
  design's escrow table (`deployment/FR-208`).

## 10. Before guest traffic counts

Check at the host what only the host can show, in this order:

1. Real ACME: `curl -vsS https://<guest>.<owner domain>/ -o /dev/null` shows a
   publicly trusted certificate for the name.
2. A real cutover beside the other: run `mix host.deploy` in both
   repositories at once. Check: both pass, one build waits for the other,
   and the owner's probe log holds no non-2xx line (`deployment/FR-209/S8`).
3. A guest drill: `host$ systemctl start <guest>-backup-restore-drill.service`.
   Check: `/var/lib/<guest>/drill/last.json` reports a pass, and
   `<owner>_prod` is untouched (`deployment/FR-207/S4`).
4. A guest in-place database restore:
   `host$ <guest>-restore database --in-place` under the owner's probe.
   Check: `<guest>_prod` holds the chosen generation, the owner's slot process
   ids are unchanged, and the probe log is clean (`deployment/FR-207/S8`).
5. A reboot: `host$ systemctl reboot`. Check: both products answer, both
   slot labels read as in step 6, and `mix host.status` is green in both
   repositories.

Guest traffic counts only after all five pass.

## 11. Set the hard ceiling

After a cutover ran under `memory_high`, add `memory_max` to each row from
the measured peak.

```sh
owner$ mix host.converge
host$ systemctl show <guest>.slice -p MemoryHigh -p MemoryMax
```

- Check: each slice shows its row's values, and the slots kept their process
  ids (`deployment/FR-205/S5`).

## Rollback

- Before step 8: drop the guest's row and site from the owner's repository and
  run `owner$ mix host.converge`.
- From step 8 on: name `<guest>` in the owner's `lagrange_products_removed`
  and run `owner$ mix host.converge`. It stops the guest's units and timers
  and removes its site, firewall rows and ledger row; `<guest>_prod` and
  `/var/lib/<guest>` stay for a later move (`deployment/FR-209/S6`).
  Check: `systemctl list-units '<guest>*'` lists nothing active, and
  the owner's probe log stays clean.
