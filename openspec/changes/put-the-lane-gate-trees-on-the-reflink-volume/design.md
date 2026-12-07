## Context

The volume exists (`loop_volume.yml`), but the evidence shows two paths still on ext4 (one slot, the seats'
directory) and one code path that never asks for a reflink on Linux.

## Decisions

- D1. One copy-flag choice by OS, the one `Handback.clone/2` has: a function in `gatehouse` that `TaskGate` calls
  (`lagrange_loop` already depends on it). Alternative rejected: another copy of the list in each caller.
- D2. The lane-gate directory is a piece of the loop root's move: `lagrange-loop-volume` takes a second root, so
  its rules (in-use check, headroom, fstab line, rename-back) apply unchanged.
- D3. The alert is the health pass's, keyed by piece, so a repeat names the same item (`coding-loop` inbox rule).

## Reuse record

Reused: `lagrange-loop-volume`, the storage role's image task, `Handback.clone/2`'s OS switch. Not used: a new
volume for the seats (a second file system breaks hard links and reflinks between seat and slot).

## Enforcement

`loop_host_loop_volume_test.exs` keys `deployment/FR-2212/S1` and `deployment/FR-2048/S1`; a task-gate test
with a fake `cp` on `PATH` keys `coding-loop/FR-2126/S1` and `S2`.

## Forward review

### Related changes

- `seed-a-new-worktree-from-the-main-checkout`: same clone idea at session start; untouched.
- `share-one-read-only-dependency-build-across-slots`: shares builds; untouched, it gains from cheaper copies.

### Options

Two-way door: each part is reverted alone: the flag list, the seats move (`lagrange_loop_volume: false`), the alert.

### Load and time budget

Removes the byte copy of about 965 M per snapshot on the volume; the move costs one idle window, to be MEASURED by task 2.2.

### Complexity

Constant per copy; the move is O(files) once per piece.

### Resource bounds

The volume is sized once by the role; reflink copies share blocks until written.

### Recursion and re-entry

None: a move is skipped while a piece is in use, so a rerun finishes it.

### Failure and degraded mode

A piece in use or without room stays and is alerted; a file system without reflink falls back to a plain copy.

### Security and tenancy

The volume keeps the owner and mode of the piece it replaces.

### Public interface

No public surface; one internal flag function.

### Observability

The `left:` alert and the gate tree copy seconds (`gate_tree_copy_seconds`).

### Second and third step

The same flag function can serve the starter and warm seeds.
