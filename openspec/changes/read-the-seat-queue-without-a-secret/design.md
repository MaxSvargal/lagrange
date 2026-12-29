## Context

See proposal.md, Why.

## Evidence

- `~/.config/lagrange/lane-gate-REPO.env` of the owner is readable by all on 178, while another account has no such file and may not use `sudo -n`.
- The refusal of a waiting run was printed to its caller alone and kept nowhere.

## Decisions

- **D1. The settings are parsed, never sourced.** Four named values are read from the first owner's file that can be read; nothing in that file runs in the reader's account.
- **D2. The shown refusal is the one the run was told.** Each waiting run leaves the text of its last look beside its queue entry. A second computation by another account would see other systemd figures and could name a different resource.
- **D3. A promise is told from a shortage.** When the run would fit without the growth still due to admitted runs, the resource is `promise`; else it is `memory` or `load`.
- **D4. Dead entries are passed over, not removed.** The next claim removes them, as today.
- **D5. The check-in calls the command**, so one place decides what a row means.

## Risks / Trade-offs

- A refusal is as old as the last poll of its run, 5 to 15 seconds.
- A run queued by an entry from before this change shows `not recorded`.

## Forward review

### Related changes

- `deployment/FR-12262` gave an attached run its ticket; the refusal is that file's second line.

### Options

Two-way door: the change can be taken back by one commit. Reading the logs of the runs would need their owner's rights and a parser for free text of old runs.

### Load and time budget

One reading of the seat and queue files, well under a second. The check-in waits at most 30 s per repository.

### Complexity

One command block and one line written per poll; no new store.

### Resource bounds

One line per waiting run, removed with its entry.

### Recursion and re-entry

`queue` takes no claim, no lock and no seat.

### Failure and degraded mode

A host without seats is left out of the check-in. A command that fails is one row of `unread`, and the rest of the check-in stands.

### Security and tenancy

Arguments of a mix gate are not shown, only its task. The command prints no setting and no environment.

### Public interface

`lagrange-lane-gate REPO queue [--json]`; the key `seats` of the check-in's JSON.

### Observability

This change is the observability of the queue.

### Second and third step

The queue of every check host in one check-in would need an ssh call per host; nobody asked for it.
