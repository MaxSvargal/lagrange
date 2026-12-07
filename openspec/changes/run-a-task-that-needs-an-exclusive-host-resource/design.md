## Context

The loop knows two kinds of open task: one it runs, and one it skips because a person does it (`coding-loop/FR-235`, `coding-loop/FR-891`). A task that needs a device only some hosts have, and that only one user may drive at a time, fits neither. RESHER's 1C stand is the first: the loop host 178 holds its key since 2026-12-06 08:02Z, a conveyor on 130 drives it outside the platform, and two sessions on it at once break both runs.

## Evidence

- MEASURED 2026-12-06, RESHER `main` at 944979d66, `git grep -E '^\s*- \[ \].*\{person: person/([0-9]+-)?stand'` over `openspec/changes/*/tasks.md`: 193 open tasks in 34 changes: 187 marked `{person: person/stand-NNN.md}` in the 33 `*-record-*-parity-goldens` changes (107 to 148) and 6 marked `{person: person/NNN-stand-*.md}` in 91 (9.1 to 9.6). None is ticked. 109 6.1 also carries a person label (a person answers OPEN-594 first). The owner's count was 191 in 35 changes; the lane counted on `main` only.
- RESHER's stand tool reads `RESHER_PARITY_HOST`, `RESHER_PARITY_USER`, `RESHER_PARITY_KEY` (an ssh key path) and `RESHER_PARITY_KNOWN_HOSTS`, never prints them and exits 3 without them (`resher@944979d66:tools/parity/stand.ex:4`, `resher@944979d66:tools/parity/mix/tasks/resher.parity.run.ex:12`).
- `packages/lagrange_resource/lib/lagrange/env.ex:53`: outside tests `Lagrange.Env.child/0` adds nothing, so every process the loop starts inherits the loop's whole OS environment. A value placed in the loop unit's environment would reach every turn and gate.
- `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:111`: a turn silent for 30 minutes is stopped. A golden recording of 66 scenarios is one long command with little output.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:155`: `IdClaims.replace/7` replaces a ref under its lease and refuses when it moved; `claim/6` creates one without force; `release/5` drops it. RESHER's `.gatehouse.exs` sets no `id_remote:`.

## Goals / Non-Goals

Goals: a stand task runs in the loop on a host with the stand; no two users hold the stand at once, the conveyor included; the stand's secrets reach only the turn that drives it; the recording is committed and replayed offline by the normal gates; a broken stand parks only the stand's tasks.

Non-goals: see proposal.md.

## Decisions

### D1. Declaration: the product says what, the host says where the values are

```elixir
loop: [
  resources: [
    stand: [
      hosts: ["HOST-178"],             # host profile `name`s (coding-loop/FR-140); illustrative
      capacity: 1,
      probe: ["mix", "resher.parity.stand", "probe"],
      role: :coder,                    # :coder or :mechanical
      env: ["RESHER_PARITY_HOST", "RESHER_PARITY_USER", "RESHER_PARITY_KEY", "RESHER_PARITY_KNOWN_HOSTS"],
      remote: "origin",                # else openspec: [id_remote:]
      silent_minutes: 90, wall_minutes: 240, gate_minutes: 60,
      artefacts: ["test/parity/golden/**"]
    ]
  ]
]
```

The host profile, which holds the only values that differ by host (`coding-loop/FR-140`), names where the values live: `resources: [stand: [env_file: "/etc/lagrange/resources/stand.env"]]`, a `NAME=value` file readable by the loop account only. The loop process never loads it into its own environment; the runner reads it when it starts the resource's turn or probe. A host in `hosts:` whose profile names no file, or whose file lacks a declared name, reads as a red probe with that cause (D6), not as a refusal.

Rejected: values in the loop unit's environment. `Lagrange.Env.child/0` passes the whole environment to every child (Evidence), so isolation would depend on every call site unsetting the names.

### D2. The lease: refs on the lease remote

Unit `n` of a resource with capacity `c` is the ref `refs/leases/<resource>/<n>`, `n` in `1..c`, on the resource's `remote:` (else the `id_remote:` setting). Its fields are the holder (`loop:<loop id>:<task>` or the `--holder` text), the host, the account, the OS pid, `taken` and `renewed` times. Take is `IdClaims.claim/6` on the first free unit; renew is `IdClaims.replace/7` under the lease every 30 s; drop is `IdClaims.release/5` under the lease. A unit not renewed for `lease_lapse_seconds` (default 300) counts as free on every host, the rule `coding-loop/FR-344` gives claims, and the next taker replaces it under its lease and records the lapsed holder in a `lease_lapsed` event.

Why the remote: the conveyor runs on 130 under another account and cannot reach 178's loop database; both reach the product's git remote, which already serialises claims with a push under lease. Rejected: `flock` on a host file (does not cross hosts), the loop database (the conveyor has no access), the heavy queue seats of `testing/FR-1518` (one host's gate runs, not a device held for a turn).

A resource with no lease remote is not usable: its tasks are skipped with the reason `resource stand has no lease remote` and one orchestrator item names the setting (the user rule: accept the config, say what is missing).

### D3. The outside user's command

`mix lagrange.loop lease take RESOURCE --holder TEXT [--wait S]`, `renew RESOURCE --holder TEXT`, `drop RESOURCE --holder TEXT`, `status [RESOURCE]` and `run RESOURCE --holder TEXT [--wait S] -- CMD ARGS...`. `run` takes a unit, renews it every 30 s while `CMD` runs, drops it when `CMD` exits for any reason, and exits with `CMD`'s status; it exits 75 without running `CMD` when no unit frees within `--wait` (default 0). `take` without `--wait` exits 75 at once when every unit is held, and prints the holders. The command runs in any checkout of the product, on any host; it needs no loop database. A `take` by a holder that already holds a unit renews that unit and takes no second.

`coding-loop/FR-199/S4` kept the orchestrator's old session lease out of the loop's tool list. The `lease` verb returns as the resource lease, which the orchestrator does not call, so this change modifies `FR-199`: its tool reference still names no `lease`, and the tool list may hold it.

### D4. Picking and waiting

`Tasks.pick/3` gives a `{resource: R}` task one of these reasons, else runs it: `resource R is not declared`, `resource R is not on this host (it is on HOST-178)`, `resource R has no lease remote`, `resource R is parked: <probe cause>` (D6). The lease is not taken at pick. The runner takes it just before the task's turn; when every unit is held it puts the task behind the rest of the line, runs the next task that does not wait on it (`{after:}` still holds), and tries again after each task. When only resource tasks are left and every unit is held, the run ends `waiting` with the wait line `waits for resource R (held by HOLDER since T)`, which is not an ask. At each tick the watch reads the lease refs and starts the change again once a unit is free (D6 for a parked resource).

Rejected: holding the lease from pick to the end of the run. A change with one stand task and twenty others would hold the stand for hours.

### D5. The turn and its gate

- The resource task's turn runs in the resource's `role` (`:coder` or `:mechanical`, `coding-loop/FR-1952`) whatever the task's `{tier:}`. Only that turn's `env` gets the declared names with the file's values. Every other process the runner, the watch or the gate starts gets each declared name of every resource set unset, so a value that leaked into the loop's environment still reaches no one.
- The turn's silence bound is `silent_minutes` (default the CLI's 30) and its wall is `wall_minutes` (default none, as today). A turn over its wall is stopped as a silent one is, and the task parks with kind `resource` and the cause `ran over its wall of N minutes`. The watch's silence item (`coding-loop/FR-886`) waits `wall_minutes` for such a run.
- A keeper renews the lease during the turn, as `Lagrange.Loop.Lease.Keeper` renews a loop's keys. A renewal that finds another holder stops the turn and parks the task with kind `resource` and the cause `lost the lease of R to HOLDER`.
- The runner drops the lease when the turn ends, before the gate: the gate never touches the resource.
- Before the task commit the runner stages the files under `artefacts:` the turn wrote, ignored ones too, and refuses the commit, parking with kind `resource`, when any staged file holds the value of a declared name of length 8 or more. The cause names the file and the variable, never the value.
- The task gate runs with every declared name unset and with `gate_minutes` as its wall (`coding-loop/FR-803`), so it grades the recording the way every later gate will: offline.

### D6. A red probe

The probe is the resource's `probe:` argv, run in the loop checkout with the resource's values, at most once per `probe_minutes` (default 10) per host; exit 0 is green. The runner reads the last result before it takes a lease; red, it takes none and parks the task with the machine kind `resource` (added to the kinds of `coding-loop/FR-792`) and the cause `probe red: <first line of output, each declared value replaced by its name>, exit N`. A resource park spends no turn, is not a coder park for the stream's park share (`coding-loop/FR-031`, `coding-loop/FR-1944`) and adds no turn to the change's spend (`coding-loop/FR-282`). The watch opens one orchestrator item `resource:<R>` per resource while its probe is red (`coding-loop/FR-054`), probes on its ticks while a resource park waits, and on a green probe closes the item, withdraws the parks with the reason `resource R is green again` and starts the changes, as `coding-loop/FR-795` restarts machine parks. Tasks without the marker run on throughout.

### D7. Migration

A product that declares no `resources:` reads no lease and starts no probe; a task it marks `{resource: X}` is skipped with `resource X is not declared`, as an attended task is. `{person: ...}` keeps its meaning. A product moves a task from `{person: person/stand-NNN.md}` to `{resource: stand}` by its own SCR, after it declares the resource and its host holds the env file.

## Risks / Trade-offs

- The resource's role turn sees the values (an agent can read the key file the path names). Accepted: that turn must drive the stand; the conveyor's sessions see the same today. The value guard (D5) keeps them out of the commit, and no other turn sees them.
- A holder that dies holds the unit for up to `lease_lapse_seconds`. Accepted: 5 minutes against a lost stand run.
- A push to the lease remote per renewal: one every 30 s per held unit, small refs, the cost `coding-loop/FR-344` already pays for claims.
- The conveyor is outside the platform. Until it wraps its stand steps in `lease run`, the loop and the conveyor can still meet on the stand; the lease makes the loop wait for a conveyor that takes it, nothing more.
- Clock skew between 130 and 178 shifts the lapse by the skew; the lapse is minutes, so a skew of seconds does not matter, and a larger one is a host fault the lease does not repair.

## Migration Plan

1. Land this change; nothing changes for any product.
2. 178's host profile names `/etc/lagrange/resources/stand.env`, written by the person who holds the key.
3. RESHER declares `resources: [stand: ...]` and writes its SCR moving the markers (prepared by lane lgstandloop-1206 outside the repository).
4. The conveyor owner wraps each stand step in `mix lagrange.loop lease run stand --holder conveyor@130 -- ...`.

Rollback: remove `resources:`; the markers then read `resource stand is not declared` and the tasks wait, as the person marker made them wait.

## Forward review

### Related changes

`mix gatehouse.openspec.related "exclusive host resource lease stand task marker person attended loop"` (2026-12-06) named `never-start-a-change-with-only-attended-tasks`, `read-a-products-own-person-task-markers`, `keep-a-product-loop-moving-in-task-order`, `tick-a-person-task-an-approved-contract-already-meets`, `run-a-task-after-the-tasks-it-builds-on` and `coding-loop/FR-235`. This change extends `coding-loop/FR-235` and `coding-loop/FR-891` (a third kind of open task beside runnable and attended), `retry-a-run-parked-on-a-machine-fault` (`coding-loop/FR-792`, `coding-loop/FR-795`: a new machine kind and its retry), and `lapse-claims-without-a-heartbeat` (`coding-loop/FR-344`: the same ref store and lapse for leases). It depends on `run-a-task-after-the-tasks-it-builds-on` for `{after:}`. Drafts `check-a-task-can-run-before-it-starts` (`coding-loop/FR-567`) and `agent-sessions-never-stall-the-loops` (`coding-loop/FR-1954`) compose with it (proposal.md, Related). `route-a-loop-host-to-its-own-seats-first` and `admit-whole-suite-runs-one-at-a-time-and-say-the-place` admit gate runs on one host's cores and do not apply.

### Options

One-way door: the lease's place and ref layout (`refs/leases/<resource>/<n>` on a product remote) is read by outside users once a conveyor wraps its steps in `lease run`; the `{resource:}` marker is written into products' tasks.

Criteria, in order: crosses hosts and accounts; never two holders; a dead holder frees the unit by itself; no new service; cheap to read on every tick.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Refs on the product's remote through `IdClaims` (reuse of the claims store) | one module over `IdClaims`, one mix verb | 10 resources: 10 ref listings per tick, 0.03 s each | the remote down stops resource tasks (not others) | ~250 |
| A row in the loop database | a resource and a lock query | same | the conveyor on 130 cannot reach 178's database: fails criterion 1 | ~200 |
| A `flock` file on the resource host | a file lock | same | holds only on one host and one account: fails criterion 1 | ~80 |
| Chosen: refs on the remote | | | | |

Switch if: a resource is shared by two products, or the remote's push latency for a renewal exceeds 5 s at the 95th percentile.

### Load and time budget

MEASURED 2026-12-06 on this host: `git ls-remote /srv/git/resher.git 'refs/claims/*'` takes 0.03 to 0.04 s over 3 runs with 1805 refs on the remote. A held unit costs one push every 30 s; the watch reads the lease refs once per tick per resource a waiting change needs; the probe runs at most once per `probe_minutes` (10) per host. A resource task's turn is bounded by `wall_minutes`.

### Complexity

O(capacity) refs per resource per read; capacity 1 for the stand. Picking adds O(tasks) marker reads, as `{tier:}` does.

### Resource bounds

One keeper process per held unit, linked to the runner, as `Lagrange.Loop.Lease.Keeper`; `lease run` holds one renewal process beside its child. Each git call gives up after 10 s (`IdClaims`). A crash leaves the ref, which lapses after `lease_lapse_seconds`; nothing else outlives the holder. The env file is read per turn and kept in no process state beyond that turn's port.

### Recursion and re-entry

A resource turn may run `mix lagrange.loop lease status`; it may not take the lease it already holds as another holder: `take` with a holder that already holds a unit renews it instead of taking a second. The task gate runs without the resource's variables, so a gate cannot reach the resource or take its lease through the product's own tools.

### Failure and degraded mode

Lease remote down: resource tasks wait with the remote named; other tasks run. Probe red or env file missing: resource tasks park with kind `resource`, one item, no breaker. Holder dead: its unit lapses in 5 minutes. Lost lease during a turn: the turn stops and the task parks with the new holder named. The person sees each as a wait line or an item, never a refusal of their own command.

### Security and tenancy

Values: only in the host's env file, readable by the loop account; never in the repository, the loop's own environment, events, asks, logs or commits (D5 value guard, D6 probe line). Only the resource role's turn on a resource task gets them; every other child gets the names unset. Trust boundary: an agent in that turn can read the values; accepted in Risks. A lease ref holds holder, host, account and pid, no secret. Tenancy: n/a: the loop runs one product's tasks; no tenant data is read.

### Public interface

New: the `{resource: NAME}` task marker; `loop: [resources:]` in `.gatehouse.exs`; host profile `resources: [NAME: [env_file:]]`; `mix lagrange.loop lease take|renew|drop|status|run`; the ref layout `refs/leases/<resource>/<n>`; the park kind `resource`; the item key `resource:NAME`; the events `lease_lapsed`. Compatible: a product with none of these sees no change; `{person: ...}` keeps its meaning.

### Observability

`mix lagrange.loop status` lists each resource's units with holder and age, and each task waiting on one. Signals: `lease_lapsed` events; the `resource:NAME` item while a probe is red; the metric of proposal.md (open resource tasks while the resource is idle).

### Second and third step

Next: other exclusive devices (a payment sandbox, a hardware token) declare themselves the same way; a capacity above 1 once the stand's slot lock is proven. At 10x: a host-level lease remote shared by products (Open Questions), and placement that sends a resource change to the host that has the resource.

## Open Questions

- Should a resource ever be shared across products (one stand, two products)? Options: (a) one lease remote per product, as here; (b) a host-level lease remote in the fleet file. Recommended: (a) now, since only RESHER uses the stand; (b) when a second product declares it.
