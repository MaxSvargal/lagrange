## Context

`restore_check` restores the dump into a scratch server, then reads the live
cluster's inventory and compares the two lists whole. On the loop host the
cluster holds about 195 databases and the restore takes hours, so the live list
has moved by the time it is read.

## Goals / Non-Goals

**Goals:** the verdict depends on the dump and its restore only; a missing or
short database still fails.

**Non-Goals:** a single-instant snapshot of the cluster.

## Decisions

### D1. Read the live inventory around the dump, not after the restore

The inventory is read before and after `pg_dumpall`. A line (`name tables`)
present in both readings was stable for the whole dump, so the dump holds that
database with that table count. A database whose line differs, or exists in only
one reading, changed during the dump and is not expected.

### D2. Expect only databases the dump names

`pg_dumpall` writes `\connect NAME` before the data of each database it dumps.
A stable database that the dump does not connect to (dropped between the first
reading and its turn in the dump) is not expected. The failure that matters, a
restore that lacks a dumped database or one of its tables, is kept: the expected
line must appear in the restored inventory unchanged.

### D3. Cost

Two inventory passes (one `psql` per database) run beside the dump: minutes
against the hours of the restore. Reading only the names before the dump and
the counts after was rejected: a table dropped mid-dump would pass.

## Evidence

- `packages/lagrange_host/priv/ansible/roles/databases/files/lagrange-pg-dumps:81`
  read the live inventory after the restore (base).
- `journalctl -u lagrange-pg-dumps.service` on 130, 2026-11-25: restored list
  196 databases, live list 195, one database extra, all counts equal.
