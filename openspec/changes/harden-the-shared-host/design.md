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

One decision is new. While this change is open, a guest's `backups` role runs no task, gated in `backups/tasks/main.yml` on `lagrange_host_guest`. A guest then holds no `<p>-backup-before-setup.service`, which `release.sh` already tolerates, and generates none of the backup secrets. The owner's physical backup covers the cluster, so the guest's database is in it. The first task of section 5 here replaces that gate with the guest form of the role.

## Reuse record

As in the parent design.
