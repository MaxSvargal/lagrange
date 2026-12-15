# Design

## Evidence

MEASURED 2026-12-15.

Source: loop DB `lagrange_loop_gate` on 178, events `turn` with `role = coder`
and `edited = false`, 2026-12-13 to 15, each classified by its closing note and
the events around it; lane reports and `keeper.log` of `~/manual/lanes-1214`
for the bridge lanes. 373 coder turns had no edit.

| Class | Turns | Wall h | Changes | Root | Fixed by |
|---|---|---|---|---|---|
| J work already present, verify-only | 55 | 8.4 | 40 | scheduling | - |
| C test DB or docker unavailable | 51 | 6.5 | 6 | pool users had no linger, no subids, no engine | `deployment/FR-9344` |
| B loop ended mid-run (reaped or orphaned) | 49 | 7.3 | 41 | watch did not count the runner's own `mix` child | `coding-loop/FR-10149` |
| D slot cannot compile, deps off the merged lock | 46 | 3.9 | 32 | an answer merged the base, deps not synced | `coding-loop/FR-10150` |
| E waits on an unlanded dependency or task | 44 | 3.2 | 25 | scheduling | - |
| R read-only turn overflowed | 31 | 2.1 | 14 | budget semantics | - |
| F waits on a person or SCR | 30 | 1.2 | 17 | escalation, by design | - |
| Z other (mostly E) | 22 | 1.9 | - | - | - |
| G red base, findings of other changes | 15 | 5.2 | 14 | red main | - |
| P base conflict | 5 | - | - | - | - |
| M other repository | 5 | - | - | - | - |
| O read-only edit refused | 4 | - | - | - | - |
| N gate host fault | 4 | - | - | - | - |
| H hook refused | 4 | - | - | - | - |
| A empty turn | 3 | - | - | cause not named | `coding-loop/FR-10152` |
| Q false positive | 2 | - | - | - | - |
| I budget too small | 2 | - | - | - | - |
| K tool time limit | 1 | - | - | - | - |

Class C: 38 of its 51 turns were one task answered again and again.

Orphans: 74 of 86 `orphaned` events read "no record ... and no agent process".
The event before them was the turn's first step 40 times, `preformat` 17,
`check` 5 and the next turn 5: the runner was inside its own `mix format`,
gate step or compile, which the watch did not count as work.

Bridge lane reports, obstacles named (one report can name several): compile of
about 10 minutes 44, unlanded dependencies 30, the 10-minute tool limit 24,
test database 24, `_build` permission 18, broken `priv` links 15, dubious
ownership 8, `GATEHOUSE_ACTOR` and `LAGRANGE_LOOP_HOST` unset.

## Decisions

- D1 (`coding-loop/FR-10149`). `Lagrange.Loop.Watch` counts a VM as work when
  its argv runs a listed `mix` task; the list gains `format`, `deps.get`,
  `deps.compile` and `compile` beside the gate tasks. `mix test` stays out: it
  stands for the loop's VM in the watch's tests.
- D2 (`coding-loop/FR-10150`). `Lagrange.Loop.Runner` runs `SlotDeps.sync`
  after an answer's base merge and before its turn; a sync that fails parks the
  run through the existing `deps_park` (hold `env:slot-deps`).
- D3 (`coding-loop/FR-10151`). The per-account build seed (`cp -Rp` of
  `_build/<env>`) rewrites each relative link of the copy to the absolute
  target the original resolved to; absolute links stay. The turn as another
  account carries the loop's `LAGRANGE_LOOP_HOST` beside `GATEHOUSE_ACTOR` and
  the `safe.directory` trust the platform already sets.
- D4 (`coding-loop/FR-10152`). `Lagrange.Loop.Health.turn_cause/1` classifies
  an empty turn's last error line into a fixed set (sudo_refused,
  not_signed_in, git_ownership, disk_full, docker, deps, build_lock,
  permission, missing_path, unknown, no_error). The cause goes into the
  harness fault, the alert key `empty_turn:HOST:CAUSE` and the run's ask, so
  one cause is one item and its fix is named.
- D5 (`deployment/FR-9344`). Role `loop_host`: `linger.yml` lingers the owner
  and each pool user; `subids.yml` plans a range for each pool user after the
  owner's; `docker.yml` includes `docker_account.yml` for each pool user before
  the owner, so the owner's facts are the ones left set.

## Not changed

- The Bash tool limit: the settings layer already sets
  `BASH_DEFAULT_TIMEOUT_MS=600000` and `BASH_MAX_TIMEOUT_MS=3600000`; one turn
  of class K.
- `GATEHOUSE_ACTOR` inference in the commit hook: a protected hook, and the
  runner already sets it for the turn.
- Classes J, E, R, F and G are scheduling and red-base classes, outside a
  turn's start.

## Forward review

### Related changes

- `lgcoderturns-1214` (a lane on coder turns) may take the scheduling classes J and E; this change touches none of them.

### Options

Two-way door: a wider task list in the watch, one more sync call, a link rewrite in the seed script, one more env var, a cause field, and role loops over the pool users. Each reverts alone.

### Load and time budget

The deps sync after a merge costs a `git rev-parse` per git dep when the slot is current. The link rewrite walks the links of one `_build/<env>` once per new lock. Each pool engine adds one rootless docker service per pool user on the loop host.

### Complexity

O(links) for the seed, O(git deps) for the sync, O(pool users) for the role.

### Resource bounds

Each pool engine holds its own image store under the user's home; three pool users on 178 add three stores.

### Recursion and re-entry

The sync is idempotent; a rerun finds nothing to move. The role's linger and subid tasks are guarded by `creates` and the plan's existing ranges.

### Failure and degraded mode

A sync that fails parks the run on `env:slot-deps`, as before a first turn. A link whose original cannot be read is left as copied. A pool user's engine that fails to start fails the converge, named by its account.

### Security and tenancy

No new grant: the turn already runs as the pool user through `lagrange-as`; the env var names a profile path, not a secret. Each pool user's engine is rootless and its own.

### Public interface

`Lagrange.Loop.Health.turn_cause/1` is new. The role reads the existing `lagrange_loop_pool_users`. Compatible.

### Observability

The empty-turn alert key and reason name the cause; `slot_deps_synced` records the move after a merge.

### Second and third step

The scheduling classes (J, E) and the red-base class (G) need their own change on what a turn is given.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/watch.ex:2868`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:6518-6545`,
`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:60-64`,
`packages/lagrange_loop/lib/lagrange/loop/health.ex:34-65`.
