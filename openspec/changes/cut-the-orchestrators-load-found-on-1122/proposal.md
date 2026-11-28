## Why

The orchestrator runs the loop by hand. Most of its decisions are ones the
runner, the watch or the host could make themselves, and the commands it
makes them with are slow and inconsistent. MEASURED 2026-11-22 from
`~/.claude/orchestrator/decisions.tsv` on the operator's Mac, rows dated
2026-11-20 to 2026-11-22:

| Decisions in 3 days | Count |
|---|---|
| All orchestrator decisions | 769 |
| Answers to loop asks | 127 |
| Person items or person commits | 132 |
| About host load | 119 |
| Stale runs or requeues after main moved | 44 |
| Merge conflicts | 36 |

MEASURED 2026-11-22 16:00 MSK on loop host dev1 (`mix lagrange.loop inbox`
and `status`, copied to `/tmp/lg-inbox-1122.tsv` and
`/tmp/lg-status-1122.txt` on 379867): the Lagrange loop had 146 open
orchestrator asks, 236 waits, 15 approvals and 9 person questions. The
steward escalated 33 thrash items, one of them an answer taken three times
with no new row. Of the 146 asks, 20 read "the base main moved (or
origin/green moved) and conflicts with branch loop/X ... merge main into
the branch ..., then answer", 29 name a dependency that has not landed, and
5 a refused task commit. The status lists 65 runs stalled as "the turn
moved no line".

The host side shows the same: the lane gate's floor at
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:128`
counts cores without steal, so checks fell back to the busier host. The
`## Evidence` section lists the files behind each lesson.

Most of the fixes are already approved and wait behind other work; this
change names them as covering, adds an Evidence paragraph to the open
drafts among them, and specifies only the gaps nothing covers.

## Evidence

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: every command
  boots Mix; MEASURED 2026-11-22 one `priority` call took about 12 minutes
  on dev1 behind the build lock of `~/loops/lagrange/_build/dev`, and the
  command refused `--reason` and any inbox switch.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  the floor counts cores without steal; MEASURED 2026-11-22 it refused at
  load 13 to 22 on 178 (32 vCPU, 30 to 46% steal) while dev1 sat at 88 to
  116 on 16 cores, and a prepush that waited proved its head on the base it
  was sent with.
- `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.approve.ex`:
  on 2026-11-22 it printed `error:` lines for unlanded dependencies and
  still committed, twice.
- `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.ids.ex`:
  on 2026-11-22 it looked for claims only on a remote named `server`; in a
  clone with only `origin` it reserved `testing/FR-1480` and `FR-1481`
  locally, which another lane had already claimed.
- 2026-11-22: a pre-push hook refusal of two person branches hid behind a
  pipe into `tail` with exit code 0, and the hook failed in a fresh
  worktree until `MIX_DEPS_PATH` named a built `deps`.

## What Changes

### 1. Asks the runner can settle itself

- **A stall on a red that only load made is rerun unchanged**
  (`coding-loop/FR-1498`). Today a gate red that failed only by ExUnit
  timeouts on an overloaded host stops the task as "the turn moved no
  line" (`coding-loop/FR-526` reuses that red), and a person answers
  "rerun unchanged". Example: run of loop `765c2128`, precommit `7181ec3`,
  1 failure by ExUnit 60 s timeouts at load 200 on 16 cores, 24 skipped.
  The runner reruns the gate once the load is under the ceiling.
- Covered by approved `decide-overflows-and-base-moves-by-a-standing-setting`
  (`base_moved: :merge`) and approved `answer-the-loops-repeated-asks-by-rule`
  (`coding-loop/FR-364`): the 20 "base main moved" asks.
- Covered by approved `close-every-ask-its-run-can-no-longer-take`
  (`coding-loop/FR-736`, `coding-loop/FR-740`): the ask "already decided by
  dev1 at 06:37Z" that stays in the inbox, and the 29 asks that wait on an
  unlanded dependency.

### 2. Loop commands without a build, one client, one vocabulary

- **Commands served by the running watch** (`coding-loop/FR-1499`). Today
  every `mix lagrange.loop` command boots Mix and waits on the build lock
  of the loop's checkout (`Lagrange.Loop.BuildLock`, `coding-loop/FR-509`).
  MEASURED 2026-11-22 on dev1: one `priority` call took about 12 minutes
  under load waiting on `~/loops/lagrange/_build/dev`; setting 12
  priorities took hours. The watch answers the read and decide commands
  over a local socket, so they need no compile.
- **A remote orchestrator client** (`coding-loop/FR-1500`). Today the
  orchestrator drives the server loop through hand-made wrappers
  (`/tmp/rs-asks/unit-lg.sh`, a `systemd-run` with the watch's
  environment). The runner wrapper sets `GATEHOUSE_ACTOR=runner`, so
  `priority` is refused (`packages/lagrange_loop/lib/lagrange/loop/priority.ex:32`);
  `priority` needs `--rev` read first; the local MCP server reached a
  different loop (rev 0). One client carries the orchestrator identity,
  reads and retries the revision itself, and names the loop it reached.
  Builds on `coding-loop/FR-404` to `FR-407` of approved
  `connect-the-orchestrator-to-its-loop-hosts`.
- **One flag vocabulary** (`coding-loop/FR-1501`). Today `--reason` is
  refused by `priority` and `inbox` takes no switch at all
  (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:234-235`). Every
  command takes the same `--by`, `--reason`, `--json` and `--host`, and
  `inbox` filters by kind and change.

### 3. Agent-launched heavy work goes through the host's admission

- **An agent's heavy test command runs through the heavy queue, one run
  per tree and command** (`testing/FR-1490`). MEASURED 2026-11-22 on dev1:
  one loop lane ran two identical molecule containers
  (`mix test --only local_play`, about 170 ansible plays) in one worktree
  at load 220 on 16 cores, and other lanes' gates timed out.
- Partly covered by draft `keep-the-gate-seat-honest` (`testing/FR-1275`,
  one gate run per worktree); this change adds its Evidence paragraph and
  extends the rule from gate runs to any heavy test command an agent
  starts.

### 4. The check host routes and refreshes its work

- **A lane-gate prepush that waited proves its head on the current base**
  (`deployment/FR-549`). The 178 lane gate proves the head as sent, so a
  train that waited hours lands stale (44 stale rows in 3 days).
  Approved `keep-a-run-whose-base-moved` (`deployment/FR-409`) does this
  for the loop host's `lagrange-prepush`, not for `lagrange-lane-gate`.
- Covered by draft `count-a-hosts-effective-cores-in-its-load-rules`
  (branch `draft/effective-cores-1122`, host-drafts-1122): the lane-gate
  floor counted `nproc` and ignored steal (178: 32 vCPU, 30 to 46%
  steal), refusing at load 13 to 22 while dev1 sat at 88 to 116.
- Covered by the converge fleet-file collision draft host-drafts-1122 is
  writing (not on origin when this was written).
- Covered by approved `bound-a-heavy-runs-schedulers-by-its-budget` and
  approved `schedule-gate-work-by-measured-cost`: the RESHER prepush that
  hit its 14400 s wall with 27 failures that all passed alone.
- Covered by approved `queue-a-detached-lane-gate-run-instead-of-refusing-it`,
  approved `end-a-lane-gate-run-when-its-client-hangs-up` and approved
  `name-every-heavy-seat-holder-and-bound-its-hold`: the 178 queue that
  sat 70 minutes with idle capacity behind a seat held by a run outside
  the queue.

### 5. Green lanes batched by the runner until trains land

- **The watch batches waiting green lanes into one prepush**
  (`coding-loop/FR-760`). Approved `land-green-lanes-in-host-trains` and
  approved `prove-landings-in-measured-batches` are 0 of N tasks done
  behind a five-change dependency chain, so each lane pays its own prepush
  and they queue (one was 11th in line). Approved
  `land-a-batch-in-one-command` (`coding-loop/FR-359`) exists as a command
  the orchestrator runs; in the interim the watch runs it on the lanes
  that wait.

### 6. No silent failures

- **A push reports the ref the remote holds** (`coding-loop/FR-761`). A
  pre-push refusal hid behind `| tail` with rc 0: two person branches
  were reported pushed and were absent. `mix gatehouse.lane.push` and the
  runbook `push` step read the remote ref back and fail when it differs.
- **The pre-push hook finds a built dependency directory in a fresh
  worktree** (`testing/FR-1489`). Today it fails until `MIX_DEPS_PATH`
  points at a built `deps/` by hand.
- **An approval's line labels match what it did** (`verification/FR-1394`).
  `gatehouse.openspec.approve --commit` prints three `error:` lines about
  unlanded dependencies and still commits; `verification/FR-1178` says
  those lines do not refuse, so they must not read as errors.

### 7. Delegation to a second account

- **A delegate account drives the loop without its secrets**
  (`deployment/FR-547`). dev2 could not read the fleet key until fixed,
  and cannot read the loop's env, so it cannot answer or set a priority.
  A delegate row grants loop commands through the served socket of
  `coding-loop/FR-1499`, as actor `delegate`, with no secret readable.
- **Agent worktrees come from a warm clone per host**
  (`deployment/FR-548`). MEASURED 2026-11-22 15:45 on 379867: four
  delegated agents, each cloning and compiling from scratch, took about 6
  cores. Approved `start-loop-worktrees-from-a-warm-build` covers loop
  slots only; this extends the seed to `mix gatehouse.lane.new`.

### 8. Person steps as one reviewed command

- **A lane's person steps are prepared by the agent and committed in one
  shown command** (`coding-loop/FR-762`). `contract.yaml` edits and person
  commits are refused inside agents, by design, so each went through a
  terminal tab of the main session: 132 person rows in 3 days. An agent
  writes the patch and trailer as a runbook; the person runs one command
  that shows every step of the lane and, on yes, applies and commits them
  all. No guard changes: the command runs as the person.
- Builds on draft `run-person-steps-from-a-runbook` (`coding-loop/FR-472`);
  this change adds its Evidence paragraph.

### 9. No chatter after a hand-back

- **A hand-back ends the session's background waiters**
  (`coding-loop/FR-763`). One finished local agent sent 10 notifications
  for leftover log waiters with no new information. Approved
  `keep-loop-agents-silent-until-the-handoff` (`coding-loop/FR-221`) cuts
  narration between tool calls; it does not cover waiters left running
  after the hand-back.

## Non-Goals

- Loosening any guard. Agents still may not edit `contract.yaml`, approved
  proposals, specs or principles, or make person commits; a person step
  stays a person's act. The delegate role grants no write a person gate
  holds.
- A new product capability. Every requirement is tooling of the loop, the
  gates and the host.
- Re-specifying what an approved change already specifies. Where one
  covers a lesson this change names it and adds nothing.
- Building the trains early. Requirement `coding-loop/FR-760` is an
  interim that ends when `land-green-lanes-in-host-trains` lands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1498`, `FR-1499`, `FR-1500`, `FR-1501`,
  `FR-760`, `FR-761`, `FR-762`, `FR-763` (added).
- `testing`: `testing/FR-1490`, `testing/FR-1489` (added).
- `deployment`: `deployment/FR-549`, `deployment/FR-547`,
  `deployment/FR-548` (added).
- `verification`: `verification/FR-1394` (added).

## Assumptions

- The thrash count (33) and the stall count (65) are read from the status
  copy of 16:00 MSK; some stalls may be fixed since.
- A heavy test command is one the repository's `heavy:` list or a known
  heavy tag names (`local_play`, `molecule`); the list is the
  repository's setting, not code.
- The served socket lives under the loop's state directory with group
  permission; a host without the watch running falls back to today's Mix
  path.

## Consumers

- Lagrange: `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` runs
  its own loop on dev1 today, through `mix lagrange.loop priority`,
  `answer` and `inbox`; with it the heavy queue
  `mix gatehouse.heavy`, the lane gate
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`,
  `mix gatehouse.lane.push` and `mix gatehouse.openspec.approve`.
  Cost: one socket listener in the watch, one client script, a check in
  two push paths, a hook resolution of `deps/`.
  Escape hatch: `loop: [serve: false]` and every command takes
  today's Mix path; the delegate and warm-clone rows are empty by default.
- RESHER: `mix.exs` at `origin/main` `a5c0ed02` depends on
  `lagrange_loop` (dev and test) and runs its prepush through
  `gatehouse.lanes`; its loop on dev1 (`/home/dev1/loops/resher`) is
  driven by the same `mix lagrange.loop` commands and the same lane gate
  on 178.
  Cost: none until it moves its pin; then the same socket and client.
  Escape hatch: the same `serve: false`, and a repository without a
  `heavy:` list routes no test command.

## Metric

One target per group, read from the orchestrator's `decisions.tsv` and the
loop's `status` and `metrics`:

| Group | Baseline (MEASURED 2026-11-20 to 22) | Target |
|---|---|---|
| 1 Asks | 127 ask answers in 3 days (42 a day); 146 open | 10 a day; 30 open |
| 2 Commands | about 12 min for one `priority` under load | p90 5 s per served command |
| 3 Heavy work | 2 identical heavy runs in one tree | 0 duplicates; 0 agent heavy runs outside the queue |
| 4 Check host | 44 stale runs or requeues in 3 days | 0 stale lane-gate landings |
| 5 Batching | 1 prepush per landed lane | 0.5 or fewer per lane |
| 6 Silent failures | 2 branches reported pushed and absent | 0 |
| 7 Delegation | about 6 cores for 4 delegated agents' setup | 1 core; 0 fresh clones |
| 8 Person steps | 132 person rows in 3 days (44 a day) | 15 a day; 1 terminal step per lane |
| 9 Chatter | 10 notifications after one hand-back | 0 |

## Impact

- `lagrange_loop`: the runner's stall path, the watch's socket, the loop
  command's switch table, the watch's batch landing.
- `gatehouse`: the heavy queue's key and the agent hook, the pre-push
  hook's dependency path.
- `gatehouse_openspec`: `mix gatehouse.lane.push`, `mix gatehouse.person`
  (draft `run-person-steps-from-a-runbook`), `mix gatehouse.openspec.approve`
  output labels, `mix gatehouse.lane.new`.
- `lagrange_host`: `lagrange-lane-gate`, the loop host role's delegate rows
  and warm clone seed.
- The orchestrator and lane protocol skills name the new commands.
- Approved changes this change names as covering are not edited. Two
  drafts gain an Evidence paragraph: `keep-the-gate-seat-honest` and
  `run-person-steps-from-a-runbook`.
