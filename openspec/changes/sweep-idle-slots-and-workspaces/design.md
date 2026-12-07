## Context

See proposal.md, Why. The tree read is `server/main` at `7fcecedd18`.

- `Lagrange.Hosting.Slots` names the serving slot by the file `.slots/serving` under the workspace; `Slots.serve/2` writes it by rename, so its mtime is the time of the last switch.
- `Lagrange.Hosting.Project` carries `archived_at` and `deleted_at`. `ReapStorage` waits a grace period, re-checks, and is `reclaim?/0`-gated before it drops a store; `IdleSandboxSweepWorker` ships disabled and refuses to sweep blind.
- `hosting_records.last_request_at` is the request clock, written by `RequestActivityScrapeWorker`.

## Evidence

Measured on production host 130 on 2026-12-06, read only (the proposal's Evidence section holds the figures): disk 119G with 1.7G free, so the three trees and logs this change names are what the disk holds.

## Goals / Non-Goals

**Goals:** the workspace bytes that can be rebuilt are reclaimed on a schedule, and a deleted project's workspace is reclaimed after a grace period; a live project loses nothing a user wrote.

**Non-Goals:** see proposal.md.

## Decisions

### D1. One worker, three rules, one selection function per rule

`WorkspaceSweepWorker` is an Oban worker on the `hosting_reconcile` queue, run daily by cron. Each rule is a pure function from facts (the workspace listing, record, project, clock, config) to a list of paths, so the rules are graded without the filesystem; the worker then removes the paths. The paths a rule may name are an allow-list of shapes: `<ws>/.slots/<a|b>/_build`, `<ws>/_build`, and for a deleted project `<ws>` itself. A path of another shape is refused before `rm`, fail closed.

### D2. What idle means is read from the registry, not from file times

- Non-serving slot: `Slots.serving/1` names the serving slot; the other slot's `_build` goes when `.slots/serving`'s mtime is older than `non_serving_build_days` (default 7). That mtime is the cutover time, the one fact the filesystem already records for it. A workspace with no serving file (`:root`) has no non-serving slot to sweep.
- Idle root build: the record's `last_request_at` and `state_changed_at` are both older than `idle_build_days` (default 14), and the record is not running a publish. A record that never served is judged by `state_changed_at` alone. Archived or live makes no difference to this rule.

A record whose clock is missing is not idle: the rule leans toward keeping.

### D3. A deleted project's workspace

A project with `deleted_at` older than `deleted_grace_days` (default 14) has its workspace removed, after its record is not in a state that serves or publishes, and after `Destroy` reported no partial failure for it. The grace lets an operator restore a deletion made by mistake from a backup before the bytes go.

### D4. It skips what is in use and never removes sources

A workspace with a publish run in a non-terminal state, or whose record is starting or serving from a path the rule would remove, is skipped and logged. The serving slot's `_build` and `_release`, a non-serving slot's `_release`, the workspace's `.git`, sources, `deps` and data are never in a rule's allow-list.

### D5. Defaults in config, one log line a pass

`config :lagrange_hosting, WorkspaceSweepWorker` carries `enabled?` (default true), `non_serving_build_days`, `idle_build_days`, `deleted_grace_days`. Each pass logs one line per rule with the paths freed, the bytes, and what was skipped and why; a path that failed to remove is logged and the pass goes on (tolerate, record, retry next day).

### Reuse record

| Candidate | Use |
|---|---|
| `ReapStorage` grace-period shape and `reclaim?/0` gate | adopted: the deleted-workspace grace |
| `Slots.serving/1` and `.slots/serving` mtime | adopted: the switch time |
| `RequestActivityScrapeWorker`'s `last_request_at` | adopted: the idle clock |
| `IdleSandboxSweepWorker` | rejected: it stops sandboxes and frees no disk; it also ships disabled |
| a file-mtime walk of every workspace | rejected: the registry already holds the clocks |
| a shell `find -mtime -delete` cron on the host | rejected: it cannot tell a serving slot from a spare and is outside the product's tests |

### Enforcement

Each rule is graded as a pure function over fixtures; one scenario runs the worker over a temp tree with a scripted clock and reads what is left on disk. No host, no sandbox and no model is reached.

## Risks / Trade-offs

- [A user returns to a swept workspace and waits for a cold compile] → bounded to one start; the retention days are config.
- [The path allow-list misses a layout variant] → the sweep removes less, never more.
- [A deleted project is restored from a backup inside the grace] → the workspace is still there; after the grace the restore brings the sources from backup.

## Migration Plan

1. Ship with the defaults; the first pass frees the existing backlog (the log line says how much).
2. Rollback: `enabled?: false`, then revert.

## Forward review

### Related changes

- `seed-a-release-slot-with-its-own-build` (draft, this lane): keeps new slots small; this change reclaims the old ones.
- `keep-a-sandboxs-workspace-on-its-gateway`, `lagrange-hosting-owns-its-gateway` (approved): where workspaces live; a sweep on a gateway runs where the worker finds the path (task 1.1 reads it).

### Options

Two-way door: the sweep removes only rebuildable bytes, except a deleted project's workspace, which waits a grace period.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A worker with three rules (chosen) | ~250 lines | one pass a day | a cold start for a swept idle workspace | ~250 |
| Host cron `find -mtime` | ~10 lines | none | removes a serving slot's build, outside tests | ~10 |
| Do nothing; grow the disk | 0 | disk fills | an outage | 0 |

Switch if: a swept workspace's cold start is reported by users more than once a week; raise the idle days.

### Load and time budget

One pass a day, a few thousand `stat` calls and removals. It runs outside business hours by cron.

### Complexity

O(workspaces) per pass.

### Resource bounds

The pass takes at most `max_per_pass` removals (default 200) so one run cannot hold the disk busy for long; the next day continues.

### Recursion and re-entry

Unique job (`unique: [period: 3_600]`): a second pass never starts beside the first.

### Failure and degraded mode

A removal that fails is logged with its path and left for the next pass. A registry read that fails ends the pass with nothing removed.

### Security and tenancy

The sweep removes paths under a tenant's own workspace root only, from the allow-list of D1; a path is built from the record's workspace and a validated slot name, never from user text. A deleted project's removal runs after `Destroy` and never before the grace period.

### Public interface

One new worker and four config keys under `config :lagrange_hosting, WorkspaceSweepWorker`; no resource attribute and no action is added.

### Observability

One log line per rule per pass naming paths, bytes and skips (D5); an operator reads the disk effect in that line.

### Second and third step

Second: a per-tenant quota that warns before the disk is tight. Third: a reflink filesystem makes slot copies cheap and the retention days can grow. Both read the same log line.
