## Context

`Store.default/2` puts the store at `<git common dir>/lagrange-test-passes`, with `skipped`, `failed`, `durations` and `steady` beside it. A seat clone's git dir is its own, so nothing is shared across seats or accounts (`deployment/FR-259`). Keys hash closure file contents (`closure.ex`), `Store.record/2` is an idempotent touch and `record_duration/4` writes a temporary file and renames it.

## Decisions

### D1. Symlinks, not a gatehouse setting

The store path is derived from the git dir, so linking the five directories needs no change to gatehouse. The links are made in `lagrange-prepush` before the unit starts, because the helper runs as the account and the seat is known there; a clone made earlier or by hand is covered too.

### D2. The shared directory is group-writable and setgid

The play creates `<repo>.passes` (2775, mirror owner, loop group). The helper and its unit run with umask 002, so files and subdirectories one account creates stay writable by the other. Merged files get `g+w`. A real directory is merged with files already in the shared one kept, then removed.

### D3. Known risk: prune is by mtime

`Store.prune` removes keys whose mtime is older than its window. A pass is only touched when recorded, so another account's recent proof of an unchanged test does not refresh it, and a prune from one seat can remove a pass the other seat would reuse. The cost is a rerun of that test, not a wrong result. Not redesigned here.

## Enforcement

- `deployment/FR-263/S1` to `S3`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real role and helper with stubs.
