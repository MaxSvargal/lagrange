## Context

Lane L4 of the production rehearsal design (review 2026-12-19, test architecture 6.2 and 6.8) needs a copy of the loop on 178 whose faults stay inside it. The role already makes images (`roles/storage/tasks/image.yml`, `roles/loop_host/tasks/loop_volume.yml`), lingering (`tasks/linger.yml`) and system slice drop-ins (`tasks/slices.yml`).

## Decisions

- One helper, `files/lagrange-rehearsal-seat present|absent`, run by `ansible.builtin.script`, holds every step and its removal, printing `changed: WHAT` per step; the task's `changed_when` reads those lines. One file keeps create and teardown symmetric and lets a test drive both against stub root tools on any machine, where `storage/tasks/image.yml` and the Postgres modules have no removal path and need root and a live cluster to test.
- The cap sits on the seat account's system `user-UID.slice`, which holds its user manager and everything it starts; `lagrange-runs.slice` belongs to the owner's user manager, so the seat cannot nest under it. The converge refuses a memory cap not below `lagrange_loop_runs_memory_max`.
- The quota is an XFS project quota on the home (`prjquota` on the mount), 2 G under the image size by default, so a disk drill hits the quota before the filesystem fills.
- State is one var, `lagrange_loop_rehearsal`: empty (untouched), `present`, `absent`.

## Forward review

### Related changes

- None open covers a rehearsal seat; `bound-the-mirror-forward-log` and `keep-each-host-role-under-a-disk-quota` touch mirrors and quotas of the live loop, not a copy.

### Options

Two-way door: `absent` removes everything the seat made.

### Load and time budget

A converge with the seat in place runs a handful of reads (getent, findmnt, xfs_io, xfs_quota report, two psql queries, two find calls): under a second. The first converge formats a sparse 60 G image: seconds.

### Complexity

One shell helper of about 200 lines, one task file, defaults and one include.

### Resource bounds

The image is sparse and bounded by `lagrange_loop_rehearsal_size_gb`; the home by the project quota; CPU and memory by the slice caps; Postgres by the role's connection limit.

### Recursion and re-entry

Every step checks the host first, so a converge after a converge, or an interrupted converge run again, changes only what is missing.

### Failure and degraded mode

The helper runs with `set -eu`: a failing step fails the converge with its message and leaves the steps before it in place for the next converge to finish.

### Security and tenancy

The seat account has no sudo and no membership of the loop group; its mirrors are writable by it alone; its Postgres role owns only its own database.

### Public interface

New vars `lagrange_loop_rehearsal` and `lagrange_loop_rehearsal_*` (defaults in `roles/loop_host/defaults/main.yml`) and the tag `rehearsal_seat`.

### Observability

The converge prints each step it changed; the seat's slice shows in `systemd-cgls` and its quota in `xfs_quota -x -c 'report -p'`.

### Second and third step

`drill.exs` for the copy and the scratch product (lanes L5 and L6); a molecule run of `present` and `absent` on the Lima scenario.
