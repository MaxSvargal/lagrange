## Context

See proposal.md, Why. The runner judges each check in
`Lagrange.Loop.Runner.judge/8` in this order: gaming refuses, an
environment kind parks on the machine, person-owned reds park
(`coding-loop/FR-524`), a filed SCR parks, then the stop, overflow and
close branches, and last `ladder/8` on `agent_findings/1`. The ladder
counts failures by `{file, message}`: a turn that moved no line stalls, a
finding seen three times stalls, then repairs, a restart on the fallback
model, and a park. Nothing in that order asks whether the diff could have
caused a finding, so a red that lives in another package or in the slot's
build reaches the coder and, unchanged, ends as a stall.

The pieces this change needs exist:

- `Gatehouse.ProjectKey.path_deps/2` reads a project's transitive in-repo
  path dependencies without evaluating `mix.exs`, or answers `:error`.
- `Lagrange.Loop.Git.fork_point/2` and `Git.changed/1` give the diff.
- `Lagrange.Loop.Worktree.prepare/2` fetches (offline first,
  `coding-loop/FR-448`) and compiles a worktree and records a `prepared`
  event with a `source` (`coding-loop/FR-451`).
- `Lagrange.Loop.Staging` reads the `prepush` verdict of a tree from the
  verdict record (`Gatehouse.Verdicts`, `testing/FR-1034`) and, with none,
  grades the tree in a scratch worktree prepared as a slot is and records
  the verdict (`coding-loop/FR-045`).
- `Lagrange.Loop.Slot` keeps the pool as `<pool>/<n>` with `<n>.owner`,
  and `take/2` returns the first slot with no owner under `take.lock`.
- `free-the-slots-parked-loops-hold` (`coding-loop/FR-587`) makes a parked
  run keep its uncommitted work under its kept ref and return its slot,
  and an answer or a restart takes a slot again.

## Goals / Non-Goals

**Goals:**

- No coder turn and no stall is spent on a red whose every finding lies
  outside what the diff can reach.
- A slot whose build is broken is used by no loop until it is rebuilt.
- The orchestrator sees a slot fault and a red base as what they are.

**Non-Goals:**

- A finer reach than the project (module or file level). A project is
  what a gate step builds, so it is the unit a diff can break.
- Rerunning a foreign red more than once. One cold rebuild separates a
  stale build from a fault that stands.

## Decisions

### D1. The reach is the touched projects and their path dependants

`Lagrange.Loop.Reach` is a pure module. `reach(root, diff, global)`
returns `:all` or a set of project directories:

1. `:all` when a diff path matches a `global` glob. The default list is
   `mix.exs`, `mix.lock`, `config/**`, `.gatehouse.exs`,
   `.formatter.exs`, `.tool-versions` and `mise.toml` at the root; a
   repository adds its own under `loop: [reach: [global:]]` (Lagrange
   adds `ops/**`, `packages/gatehouse/**` and
   `packages/gatehouse_openspec/**`, whose code every gate step runs).
2. Each diff path's project: the nearest enclosing directory that holds a
   `mix.exs`, the root project for paths outside every package
   (`openspec/`, `docs/`).
3. Every project of the repository whose `path_deps/2` includes a touched
   project. A `path_deps/2` that answers `:error` for any project makes
   the reach `:all`.

The root project depends on every package by path, so it is in the reach
of any package diff: a finding located at the root (`openspec/**`,
`docs/**`, the root `lib/`) is never foreign. A diff that touches only
the root project reaches only the root.

`foreign?(finding, reach, apps, diff)` takes the locations of design D2
and is true only when there is at least one and none is in the reach.
`:all` makes every finding own.

Alternatives: the gate's own "steps the diff reaches" (rejected: a step
such as `gettext` or `package_surface` runs over every package once it
runs at all, so it cannot say which package a finding is in); a reach by
module call graph (rejected: needs a compiled xref of the whole tree on
every check, which is what is broken in the slot fault case).

### D2. A finding is located only by what it states

Three sources, in the finding as `Lagrange.Loop.Gate` returns it:

| Source | Location |
|---|---|
| `file` | its project |
| a `packages/<dir>` path in `message` (as `package_surface` and `gettext` write them) | `packages/<dir>` |
| `could not compile dependency :<app>` in `message` | the project whose `mix.exs` declares `app: :<app>`; a Hex dependency is located in the reach when the diff touches any `mix.exs` or `mix.lock`, else outside it |

The application table is read from each project's `mix.exs` with the same
literal read `Gatehouse.ProjectKey` uses, never by evaluating it. A
finding with no location is own: the platform cannot show it is not the
task's.

### D3. One cold rebuild, then the same check

The rebuild is not a seed copy: the seed of the slot's key
(`coding-loop/FR-446`) may carry the same broken build. It removes the
worktree's `deps/` and every `_build/` under it and calls
`Worktree.prepare/2` with `offline: true` and `source: "rebuild"`, so the
`prepared` event carries the cost and whether the cache was hit. The
check then runs as it ran before, with `--base` unchanged and no reuse.
The runner records one `foreign_red` event:

```
%{"task" => id, "check" => gate_run_id, "rerun" => gate_run_id | nil,
  "outcome" => "cleared" | "own" | "standing" | "rebuild_failed",
  "foreign" => [step], "tree" => tree}
```

The branch sits in `judge/8` after the SCR branch and before the stop,
overflow, close and ladder branches. It recurses into `judge/8` once with
the rerun's check; the run state keeps the trees it rebuilt for, so a
second all-foreign red on the same tree goes straight to D4. The same
branch serves the start check of a task, which reaches `judge/8` through
the same path.

Alternatives: rerun without a rebuild (rejected: the b42073bd rerun of
`gettext` failed the same way on the same build); move to a fresh slot
first (rejected: needs a free slot, which on dev1 on 2026-11-19 there was
none of, and loses the incremental build when the fault is a stale
artifact the rebuild clears).

### D4. The base verdict decides base or slot

After a standing foreign red the runner needs one fact: does the finish
gate fail on the base alone? It reads it the way the staging deploy does.
`Staging.prepush/3`'s read-or-grade becomes a public
`Lagrange.Loop.BaseVerdict.fetch(root, commit, gate, opts)` that both
call. It returns `{:ok, verdict}` from the record, or grades the tree in
the scratch worktree under the backoff `Staging` already keeps and writes
the verdict. The scratch worktree is shared by the repository's loops
through its fixed path and lock, so two loops on one base grade it once.

- A failed verdict whose `failed` rows name a step of a standing foreign
  finding: the base. The run parks with cause `base` and
  `"base" => commit`; the slot is fine and is returned as any park
  returns it. The watch restarts the task once the base head is not that
  commit, by the watch's existing base-move wait of `coding-loop/FR-524`.
- Anything else (an `ok` verdict, or a failure on other steps only): the
  slot. The run parks with cause `host`, class `env`, fault
  `slot <path>`, the slot is marked (D5) and returned. The watch starts
  the task again in a slot with no mark, once per task and base commit; it
  reads the count from the task's `foreign_red` and park events.
- An ungraded base (the scratch worktree failed to prepare): the slot,
  with the preparation's output in the fault. The scratch worktree is
  prepared from the seed, so a seed fault shows here too.

Alternatives: run the precommit gate with `--all` on the base (rejected:
no record holds its verdict, so every loop would pay it again); wait for
the host prepush verdict of the base push (rejected for now: it lands
only with the change that moves prepush to the loop host, and then
`BaseVerdict.fetch/4` finds it in the record and grades nothing).

### D5. The unhealthy mark is a file beside the owner file

`Slot.mark(path, data)` writes `<n>.unhealthy` as JSON (`reason`, `at`,
`run`, `log`); `Slot.take/2` skips a slot with the file, under the same
lock. The watch's tick calls `Slot.recreate/2` for each marked slot with
no owner: it removes the worktree through `git worktree remove --force`,
its `deps/` and `_build/`, deletes the mark and records
`slot_recreated`. The next take finds a missing slot and seeds it as
`coding-loop/FR-447` seeds a missing one.

`Lagrange.Loop.Health` keeps one item of kind `slot_fault` per mark, as
it keeps `red_base`, and closes it on `slot_recreated`.

### D6. Status and the brief

`Status` adds `unhealthy_slots` (text and JSON) from the marks;
`Orchestrator.brief/2` lists the open `slot_fault` items and, per change,
the newest `foreign_red` outcome when it is `standing`.

### Enforcement

The rule is enforced in code, at one place: `judge/8` calls
`Reach.foreign?/4` before `agent_findings/1`, and `agent_findings/1`
drops every finding marked foreign, so no other path can hand a foreign
finding to the coder. The tests of FR-627/S7 and FR-628/S3 grade that
the prompt and the ladder see no foreign finding. `Slot.take/2` is the
only taker of a slot, so the mark is enforced at take.

## Reuse record

| Candidate | Decision |
|---|---|
| `Gatehouse.ProjectKey.path_deps/2` | adopted for the reach: already the transitive in-repo dependency read the gate uses to key passes |
| `Lagrange.Loop.Git.fork_point/2`, `Git.changed/1` | adopted for the diff |
| `Lagrange.Loop.Worktree.prepare/2` and `Lagrange.Loop.Prepared` | adopted for the rebuild and its `prepared` event |
| `Lagrange.Loop.Staging` read-or-grade of `prepush` (`coding-loop/FR-045`) and `Gatehouse.Verdicts` | adopted, extracted to `Lagrange.Loop.BaseVerdict` so the deploy and the runner share it |
| `Lagrange.Loop.Slot` owner file and `take.lock` | extended with the mark |
| `Lagrange.Loop.Health` item pattern (`red_base`, `stall`) | adopted for `slot_fault` |
| `coding-loop/FR-587` slot return and restore (`free-the-slots-parked-loops-hold`) | adopted for a parked run's slot and its restart |
| `coding-loop/FR-524` base-move wait | adopted for the base park |
| `testing/FR-1250` base rerun in `package_repeat` | not adopted: a test-only rerun inside one gate step; this change is about whole checks |
| `Lagrange.Loop.HostFault.classify/3` (`probe-a-held-stream-and-skip-host-faults`) | extended through SCR-001 with the slot fault |
| `Lagrange.Loop.Stalls` (`coding-loop/FR-476`) | not adopted: it retries a stalled change once the base moves; here the run never stalls |

## Risks / Trade-offs

- [A foreign finding the diff did cause, through something the reach
  cannot see (a compile-time file read, an environment variable)] → the
  rebuild and the base verdict still run; a green base makes it a slot
  fault, the restart in another slot fails the same way, and the second
  slot fault leaves an orchestrator item. Cost: one rebuild and one
  restart, no coder turn.
- [A cold rebuild under load] → not measured yet; for scale, the
  b42073bd `gettext` step alone ran 936.8 s at load 42.24. The rebuild
  goes through the host's heavy-run admission as any preparation does.
  Task 7.1 measures it.
- [A base graded in the scratch worktree costs a `prepush`] → once per
  base tree per repository, and the staging deploy needs the same verdict
  for the same tree.
- [The b42073bd findings were most likely a red base, not a slot] → the
  base verdict handles it; the change saves the coder turns either way.

## Migration Plan

Deploy with the loop. A `gate_run` written before this change has no
foreign mark; it is read as all own, so FR-526 reuse is unchanged for it.
No data migration. Rollback: revert; a leftover `<n>.unhealthy` file is
then ignored by the old `take/2` and the slot is used as before.

## Evidence

- 2026-11-20, dev1: 74 task attempts, 35 ticked, 27 parked, 11 stalled
  (the orchestrator's count from the loop events).
- Loop b42073bd, change `reserve-run-units-per-product-on-a-shared-host`,
  task 1.1 (a diff in `packages/lagrange_loop`): turns of 766458 and
  317631 weighted tokens, each ending `check failed: 3 findings
  (package_surface, gettext, source_rules)`, then `task 1.1 stalled: the
  turn moved no line`. Log `_loop/gates/b42073bd-precommit-c850bae.log`
  on dev1, 552 lines:
  - `package_surface`: no file; `packages/lagrange_hosting: api.snapshot
    differs from the source` (three new functions of
    `Lagrange.Hosting.Beam.Placements` and the idle sandbox sweep).
  - `gettext`: `packages/lagrange_billing` and
    `packages/lagrange_hosting`: a fresh extract differs, after
    `== Compilation error in file lib/lagrange/accounts/gettext.ex ==`,
    `:expo_po_parser.parse/1 is undefined`, `could not compile dependency
    :lagrange_kernel`; 936.8 s at load 42.24 over a ceiling of 24, the
    load rerun failed the same way.
  - `source_rules`: `packages/lagrange_hosting/lib/lagrange/hosting/beam/eviction.ex:93`
    `read_then_filter`; 683 s at load 34.44, rerun 229 s at load 21.9,
    exit 1.
- None of `lagrange_hosting`, `lagrange_billing` or `lagrange_kernel`
  depends on `lagrange_loop` by path (their `mix.exs`), so D1 marks all
  three foreign.
- `eviction.ex` came with commit 28107ef0a and its findings were cleared
  on main by 4833710ea ("Clear the eviction landing's gate findings on
  main"): main was red at the time, so two of the three findings were
  the base's and the `gettext` one a broken dependency build.

## Open Questions

- Whether a rebuild that clears a red should also replace the warm seed
  of its key. Recommended: no until the `foreign_red` events show a seed
  fault recurring across slots; the second slot fault already surfaces
  it.

## Forward review

### Related changes

`mix gatehouse.openspec.related "foreign red check outside diff rebuild
slot unhealthy"` named `free-the-slots-parked-loops-hold` (adopted: the
slot return and restore of a parked run), `reuse-a-start-check-across-changes`
(its repository-wide reuse inherits the FR-526 exception for an
all-foreign red), and `coding-loop/FR-274` (the red base item, left
as is). Also built on: `probe-a-held-stream-and-skip-host-faults`
(extended by SCR-001: cause `base`, slot fault as host evidence),
`start-loop-worktrees-from-a-warm-build` (the slot pool and the
`prepared` event), `keep-a-product-loop-moving-in-task-order`
(`coding-loop/FR-529`, the compile before the first turn, which this
change does not replace). Unrelated despite the words: the release slots
of `deployment/FR-086` and `keep-the-slot-node-flags-out-of-rpc`.

### Options

Two-way door: the reach, the rebuild and the mark are loop-internal; the
new events and the `<n>.unhealthy` file are additive and an old loop
ignores them, so a revert costs nothing but the behaviour.

### Load and time budget

The reach reads each project's `mix.exs` once per check: about 60 small
files on Lagrange, under 50 ms. The rebuild is a cold compile of the
slot, paid only on an all-foreign red, in place of one or more coder
turns of 300000 to 800000 weighted tokens; task 7.1 measures its wall
time. The base grade is one `prepush` per base tree per
repository, often already in the record.

### Complexity

The reach is O(projects + diff paths); locating a finding is O(message
length). Today about 60 projects and diffs under 100 paths.

### Resource bounds

One rebuild per task run and tree; one base grade per base tree and
repository, under the scratch worktree's lock and the staging backoff;
one restart per task and base commit after a slot fault. One mark file
per slot, removed on recreation. A crash mid-rebuild leaves a slot with
no build, which the next take or the rebuild of the next run prepares.

### Recursion and re-entry

`judge/8` re-enters itself once with the rerun's check; the rebuilt-tree
set in the run state stops a second rebuild. The base grade runs the
finish gate in the scratch worktree, never in the slot, and never through
the runner, so it cannot trigger another foreign red.

### Failure and degraded mode

A failed rebuild is a slot fault. A base that cannot be graded is a slot
fault with the preparation's output. A reach that cannot be read is
`:all`, which is today's behaviour. A pool with every slot marked starts
no loop, and the watch's slot wait (`coding-loop/FR-586`) names the marks
until the watch recreates a slot.

### Security and tenancy

n/a: the change reads repository files and gate output on the loop host
and writes events and a mark file; no secret, tenant or trust boundary is
crossed.

### Public interface

New: `loop: [reach: [global:]]`; events `foreign_red` and
`slot_recreated`; `prepared` source `rebuild`; park cause `base` (through
SCR-001); item kind `slot_fault`; `status --json` key `unhealthy_slots`;
`Lagrange.Loop.Reach`, `Lagrange.Loop.BaseVerdict`, `Slot.mark/2`,
`Slot.recreate/2`. Changed: a `gate_run` finding carries `foreign`. All
existing keys stay.

### Observability

The `foreign_red` events count all-foreign reds by outcome; `prepared`
with source `rebuild` gives their cost; the `slot_fault` item and
`unhealthy_slots` show broken slots. The alarm: a `slot_fault` item open
longer than one tick with a free slot means recreation failed.

### Second and third step

With foreign findings marked, the stall and park counts can be split by
cause on the dashboard, and the warm seed can be refreshed from a slot
whose rebuild cleared a red (Open Questions). At 10x projects the reach
stays linear and cheap; at 10x loops the base grade stays one per base
tree.

### Grounding

`Lagrange.Loop.Runner.judge/8` and `ladder/8` (runner.ex, about line
1927); `Lagrange.Loop.Worktree.prepare/2`; `Lagrange.Loop.Slot.take/2`;
`Lagrange.Loop.Staging` `prepush/3` and `grade/4`;
`Gatehouse.ProjectKey.path_deps/2`; the gate log in Evidence.
