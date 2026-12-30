## Context

The console reads runs as states (`observability/FR-022`). A loop host's
state reporter writes them from its checkout; a machine without a loop
has its lane states derived by the ingest from its forwarded events
(SCR-004 of `watch-the-platform-from-a-console-app`). Gate runs and
deploys have no writer on either path, subagents have a writer on the
loop path only, and a landing loses its outcome when its entry closes.

## Goals / Non-Goals

Goals: every run kind the console's model names has a writer on the
machine where it runs, and every panel that reads runs or landings
shows records or a plain empty state that names why.

Non-goals: see the proposal. The forwarder and the agent unit are
`keep-events-as-rows-with-one-agent-per-machine` and
`report-every-machine-in-one-shape`.

## Decisions

D1. A loop-side run is a file the state reporter reads, as `agent.run`
already is. The gate runner writes `gatehouse/gate-runs/<id>.json` at
its start and removes it at its end; a file older than a day is skipped,
as the reporter skips an old subagent file. Rejected: a new GenServer in
the gate runner, which runs as a short mix task.

D2. A run on a machine without a loop is derived from events by the
ingest, as `Lagrange.Observability.Lanes` derives `lane.run`. One module
`Lagrange.Observability.Runs` derives `agent.run` from `agent_run`
events and `deploy.run` from `deploy_run` events, each closed by its end
event or after a day without one.

D3. The loop runner keeps the subagent files itself from its turn
stream: a `tool_use` that starts a subagent opens the file and its
`tool_result` removes it. The plugin hook stays for sessions outside the
loop. Task 1.2 first records how many loop turns started a subagent in
the last 7 days, so the fix is measured against a real count.

D4. A land entry's closing value carries the outcome that
`Gatehouse.OpenSpec.Land` already writes (status, step, finding), so the
console reads the recent outcomes from the subject's change history and
the landing entry's steps from its earlier changes, with no new store.

D5. A catalog row names its writer module, and a state figure counts
its changes in the range (`StateEvent` rows) instead of the subjects
that exist now. A test fails when a kind any page reads is absent from
the catalog.

## Evidence

MEASURED 2026-11-24 on the loop host (130.17.17.61), read-only. The
console database refused dev2 (`permission denied for database
"lagrange_console_staging"`, no CONNECT privilege), so the rows below
come from the loop checkouts' `gatehouse/state-reported.json` (subjects
reported now) and `gatehouse/events.jsonl` (events since 2026-11-17)
read as dev1, and from the code. No observe agent process or unit runs
on the host (`ps` over all users, `systemctl list-units`), so none of
these records reach the console from this host today; that is
`report-every-machine-in-one-shape` task 3.2.

| Page | Panel | Source | Writer | Status | Covering change |
|---|---|---|---|---|---|
| Overview, Machines | running checks | state `gate.run` | none | 0 subjects; no writer in any package | this change, 1.1 |
| Overview, Machines | running subagents | state `agent.run` | loop state reporter from `agent-runs/` files | 0 subjects; no `agent-runs/` in either loop checkout | this change, 1.2, 1.3 |
| Overview, Machines | running seat runs | state `seat.run` | loop state reporter | 0 subjects now; writer exists | covered (writer); catalog label: this change, 2.3 |
| Overview, Machines | orchestrator lanes | state `lane.run`, `gate.median` | ingest `Lanes` | derived from forwarded orchestrator events | covered; catalog row: this change, 2.3 |
| Overview | Deploys | state `deploy.run` | none; deploy log file only | fixed `not collected` | this change, 1.4, 2.1 |
| Overview | Landing, Cheap checks | state `land.entry` steps | loop state reporter | fixed `not collected` | this change, 1.5, 2.2 |
| Overview | Landing, Recent | state `land.entry` outcome | loop state reporter closes with bare `closed` | fixed `not collected`; 20 `land.entry` changes in the last 30000 loop events | this change, 1.5, 2.2 |
| Overview | Landing, queue | state `land.entry` | loop state reporter | 0 subjects now | covered |
| Metrics | catalog | counts and states | console `Catalog` | 4 rows "not reported yet", 2 of them written; 5 read kinds missing; state count from current subjects | this change, 2.3 |
| Metrics | gate step summary row | event `gate_steps` | agent | not sent yet | `keep-events-as-rows-with-one-agent-per-machine` 2.2, 5.1 |
| all | host records from this host | agent batches | `mix lagrange.observe.agent` | no agent unit on the host | `report-every-machine-in-one-shape` 3.2; `keep-events-as-rows-with-one-agent-per-machine` 4.1 |

Loop events since 2026-11-17 in the Lagrange loop checkout: 38309
`gate_step`, 12600 `state`, 1011 `gate_run`, 717 `loop_turn`, 406
`loop_outcome`, 170 `loop_repair`; no `task_landed`, `agent_usage`,
`lane_setup` or `land`. Subjects reported now: 551 `openspec.change`,
512 `loop.item`, 157 `loop.ask`, 29 `loop.hold`, 5 `seat.median`, 1
`loop.slots`; RESHER's loop adds 6 `loop.task_run`.

Subagents started by loop turns, MEASURED 2026-11-24 on the loop host
(130.17.17.61) for task 1.2, read-only: the agent CLI session files of
the last 7 days under the loop worktrees and slots, 324 on seat dev2 and
317 under dev1, 641 in all, hold 0 `tool_use` calls of `Agent` or `Task`.
The coder's `--tools` list (`Lagrange.Loop.RolePrompt`) holds no subagent
tool, so today the count is 0; the runner's records cover a role or a
list that allows one.

## Risks / Trade-offs

- A gate run killed hard leaves its file; the one-day skip ends it in
  the console late. Accepted: the same rule holds for subagents.
- Deploys from a machine with no forwarding agent stay unseen until the
  agent unit of `report-every-machine-in-one-shape` lands.

## Migration Plan

None: new files and event kinds; old readers ignore them.

## Open Questions

None.
