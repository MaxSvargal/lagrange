## Context

`host-two-products-on-one-machine` holds the design for the whole shared host, and its `design.md` stays the authority for every line here. This change implements the sections the first change left out when it was cut to the boot path, in the order the first change's `tasks.md` gave them. The budget's numbers wait on the measurement in that design's migration step 3.

## Goals / Non-Goals

**Goals:** the sections of the parent design named in the proposal, with the parent's oracles.

**Non-Goals:** as in the parent.

## Decisions

Each line below names the parent design's section it implements.

- Watchers and cluster restarts: section 5, "Alerts", and section 2, `pg-upgrade.sh`.
- Build slice, build lock and cutover: section 3, "Builds", and section 6, the order.
- After-reload commands and `srv0`: "The edge", "Runtime routes".
- Budget: section 3.
- Backup, restore and escrow: section 5.
- Removal: section 6, "Removal".
- Contract: section 7.
- Runbook: "Migration Plan".

One decision is new. While this change is open, a guest's `backups` role runs no task, gated in `backups/tasks/main.yml` on `lagrange_host_guest`. A guest then holds no `<p>-backup-before-setup.service`, which `release.sh` already tolerates, and generates none of the backup secrets. The owner's physical backup covers the cluster, so the guest's database is in it. The first task of section 5 here replaces that gate with the guest form of the role: `backups` joins the tenant play, and a guest backs up its own database dump, files and objects under its own keys, bucket and restic repository, never the owner's, while the owner keeps pgBackRest and the physical drill.

## Reuse record

As in the parent design.

## Readings

- A watcher on an absent or unused unit (task 1.1). `product-alert check` asks `systemctl show <unit> -p ActiveState -p NRestarts` for each watched unit and skips it only when `systemctl` exits non-zero. For a unit with no file, `systemctl show` exits 0 with `ActiveState=inactive` and `NRestarts=0`, so the unit never reads as failed and its restart count never moves: an absent unit raises no alert, and it costs one `systemctl` call per check and a restart sample in the state directory. A guest's list is narrowed to what it answers for, so its `check --dry-run` names no unit of the machine and its state holds no sample of one. The parent design is archived, so the reading is recorded here.
