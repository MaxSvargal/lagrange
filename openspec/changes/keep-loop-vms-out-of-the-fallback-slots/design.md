## Context

See proposal.md, Why. The fallback slots (`coding-loop/FR-1919`) cap heavy runs that compile on the loop host when no seat answers; the loop's own VM and short read-only commands took slots too and held them for the VM's lifetime.

## Decisions

- **D1. The VM runs on a cached build.** `mix lagrange.loop ...` is long-lived and light; it uses the newest cached build of its repository, as an agent hook does (`deployment/FR-1676/S7`), and never counts toward the cap.
- **D2. Read-only commands bypass routing.** `mix help` and the listed `lagrange.loop` subcommands need neither a slot nor a seat.
- **D3. A lease, not a kill.** A slot older than `LAGRANGE_MIX_SLOT_MAX_S` stops counting; the next run takes a new generation of the slot file and logs what it reclaimed. The old holder runs on, so no work is lost.

## Forward review

### Related changes

- `admit-a-fallback-run-under-a-cpu-ceiling` (draft, modifies `coding-loop/FR-1919`): composes; this change adds requirements beside it instead of modifying the same one.
- `decide-the-loop-host-mix-route-in-elixir`: moves these rules into the Elixir router later.

### Options

Two-way door: the slot file format keeps its old fields, so reverting the shim restores the old counting.

### Load and time budget

One `stat` and one read per slot file per heavy run.

### Complexity

Two branches in `lagrange-mix`'s routing: the read-only bypass and the age check.

### Resource bounds

The slot count stays capped; a reclaimed slot can briefly let one more run compile than the cap while the old holder finishes.

### Recursion and re-entry

None: a reclaimed holder never re-takes its slot.

### Failure and degraded mode

A slot file that cannot be read counts as held, as today.

### Security and tenancy

None new: the slot directory keeps its mode; no process is signalled.

### Public interface

Role setting `LAGRANGE_MIX_SLOT_MAX_S`; slot file fields pid, start time, command.

### Observability

Each reclaim prints one stderr line and appends it to `build-fallback.log`.

### Second and third step

Report reclaim counts in the health pass.
