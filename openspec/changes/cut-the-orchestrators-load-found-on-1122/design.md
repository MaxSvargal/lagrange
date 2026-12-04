## Context

Three days of orchestration (2026-11-20 to 22) took 769 orchestrator
decisions. The proposal's Why tables them. Most of the fixes are already
approved and wait behind other work. This design covers only the fourteen
requirements nothing else specifies. Each group can land on its own.

## Goals / Non-Goals

Goals: fewer decisions reach the orchestrator, a loop command takes seconds,
heavy work goes through admission, and no failure looks like success.

Non-Goals: the proposal's list. No guard is loosened, and no approved change
is restated.

## Decisions

### D1. A load red is known by its failures, not by its exit code

`coding-loop/FR-1498` reads the red's failure report (`Gatehouse` failure
classes) and the load the gate recorded with it. A red with only ExUnit
timeouts, no "fails alone" test and load per core over `load_per_core`
counts as a load red. Rejected: rerunning every red at high load, which
would spend gates on real reds, the waste `rerun-an-overload-red-only-where-load-can-change-it`
measured.

### D2. The watch is the server, and the client is a script

`coding-loop/FR-1499` adds a listener to the watch's process. The watch
already holds the store and the priority revision, so it is the one writer.
The client is a shell script installed with the loop, with no Mix and no
BEAM boot. It writes one line of argv and reads the reply. Rejected:
caching the compile (the lock is the wait, not the compile itself), and a
second daemon (one more unit to keep alive).

### D3. Identity comes from the client, the rights from the socket's group

`coding-loop/FR-1500` sends the actor with the command. The watch takes
`orchestrator` from the person's SSH login and `delegate:USER` from a
member of the delegate group (`deployment/FR-547`), and never takes the
unit's `GATEHOUSE_ACTOR`. The rev retry lives in the client, so `priority`
keeps its compare-and-set.

### D4. One switch table

`coding-loop/FR-1501` adds `:by`, `:reason`, `:json` and `:host` to every
entry of `@takes` in `lagrange.loop.ex` and adds `:kind` and `:change` to
`inbox`. A command that writes no event ignores `--reason`.

### D5. A duplicate heavy run is a join

`testing/FR-1490` keys a run by `{tree, argv}` in `Gatehouse.HeavyRun`. An
enqueue whose key matches a queued or running run returns that run's id to
`wait`. The agent hook rewrites the Bash command only when the repository's
`heavy:` list matches, so the list is the repository's setting and not
package data.

### D6. The lane gate refreshes as the loop prepush does

`deployment/FR-549` takes the merge step of `deployment/FR-409` into
`lagrange-lane-gate` at admission.

### D7. The watch calls the batch command, it adds no lander

`coding-loop/FR-760` calls `mix lagrange.land --batch` (`coding-loop/FR-359`)
from the watch tick. When `land-green-lanes-in-host-trains` lands, its
lander takes over and this path is removed by that change's tasks.

### D8. A push is proved by reading the remote back

`coding-loop/FR-761` runs `git ls-remote REMOTE REF` after the push. Only
the remote's answer counts, so a pipe on the caller's side cannot hide a
refusal.

### D9. The hook's deps path

`testing/FR-1489` resolves the main worktree from `git rev-parse
--git-common-dir`, then the warm seed of `deployment/FR-548`.

### D10. Line labels follow the outcome

`verification/FR-1394` relabels the non-refusing `ready:` and `unbacked:`
lines as `note:`, and prints a last line that names the commit.

### D11. Prepared person steps reuse the runbook

`coding-loop/FR-762` writes a runbook of `coding-loop/FR-472` under
`openspec/changes/<change>/person/` or the lane's `person/` directory, with
the patch beside it. `mix gatehouse.person --lane` shows every step, then
asks once. It runs as a person-gated command, so the hook of
`run-a-person-gated-command-after-a-chat-answer` still decides who may run
it.

### D12. The hand-back stops what the session started

`coding-loop/FR-763` is a rule in the lane protocol skill and the
`lane-worker` definition. The hand-back record gains a `left_running` field.

## Enforcement

Each requirement is enforced by its scenarios' tests in the package that
owns the code (lagrange_loop, gatehouse, gatehouse_openspec, lagrange_host),
run by `precommit` and `prepush`. `coding-loop/FR-763` is enforced by the
hand-back record's `left_running` field, which `mix gatehouse.lane.report`
reads, and by the skill's text check.

## Risks / Trade-offs

- A socket is one more surface. It is group-readable only, and it accepts
  only the listed commands.
- A load rerun can hide a slow test that only fails under load. It runs once,
  and the second red is final.
- A batch delays a lane whose partner is red. The bisection of
  `coding-loop/FR-359` lands the passing half.

## Migration Plan

Every setting defaults to today's behaviour: `serve` on with a Mix fallback,
empty `heavy:`, empty delegate and warm-clone rows.

## Open Questions

None.

## Reuse record

- `Lagrange.Loop.Runner`, `Lagrange.Loop.Stalls`, `Lagrange.Loop.LoadAdmission`
  (`packages/lagrange_loop/lib/lagrange/loop/`): the stall path and load reading for D1.
- `Lagrange.Loop.Watch`, `Lagrange.Loop.Priority`, `Lagrange.Loop.Orchestrator`,
  `Lagrange.Loop.BuildLock`, `Lagrange.Loop.Mcp`: the writer, the actor
  checks and the MCP entry for D2 and D3.
- `Mix.Tasks.Lagrange.Loop` `@takes` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:220`): D4.
- `Gatehouse.HeavyRun` and `Gatehouse.HeavyRun.Arrival` (`packages/gatehouse/lib/gatehouse/heavy_run.ex`): D5.
- `lagrange-lane-gate` and `lagrange-prepush` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/`): D6.
- `Lagrange.Loop.Land`, `Lagrange.Loop.Batch`: D7.
- `Gatehouse.OpenSpec.LanePush` (`mix gatehouse.lane.push`) and the draft
  `mix gatehouse.person`: D8 and D11.
- `Gatehouse.Push` and `mix gatehouse.githooks`: D9.
- `Gatehouse.OpenSpec.Approve` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex`): D10.
- The warm seed of `start-loop-worktrees-from-a-warm-build` and
  `mix gatehouse.lane.new`: `deployment/FR-548`.
- The lane protocol skill and `Lagrange.Loop.HandBack`: D12.
