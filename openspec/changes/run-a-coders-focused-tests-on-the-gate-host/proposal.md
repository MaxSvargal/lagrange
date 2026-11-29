## Why

The owner wrote on 2026-11-28 (translated): "We are bound by 130 at load 100
while 178 idles: optimise, apply as hotfixes." The orchestrator's evidence of
the same day: 130 read load 70 to 100 on 16 cores while 178 was 41% idle on
64 cores with 27 GB free. In the 40 newest coder transcripts
(`/home/dev1/.claude/projects/-home-dev1-loops--loop-slots-*`, counted by
`~/lanes/.bash.py`) coders ran about 140 `mix test` commands inside their
slots on 130, plus compiles.

No route sends a focused run to the check host. The lane gate takes only
precommit, prepush, `step:NAME` and `precommit-step:NAME`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:106`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:142`),
so neither a coder nor a lane can run named test files on 178 (lanes
lggreen-1128 and lgsteward4-1128 both hit this). The coder prompt tells the
coder to run a bare `mix test` in the slot
(`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:45`). A slot's
precommit already has a route to 178: `Lagrange.Loop.Gate.Route.choose/2`
(`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:22`) picks the seat
and `Lagrange.Loop.Gate.Bundle.send/3`
(`packages/lagrange_loop/lib/lagrange/loop/gate/bundle.ex:18`) sends the
worktree's tree.

## What Changes

- **`deployment/FR-1623`: a `files:PATH[:LINE][,PATH...]` gate.** The lane
  gate runs exactly the named test files from a bundle or `--commit`, as a
  light gate with the precommit's seats, floor, wait and verdict lines, and
  prints only the failures and one summary line.
- **`coding-loop/FR-1660`: `mix lagrange.focus PATH[:LINE] ...`.** In a slot
  it asks the precommit route; a remote decision sends the files gate to
  that seat, a local one, a refusal or a lost run runs `mix test` here.
- **`coding-loop/FR-1661`: the coder prompt names that one command** in its
  `<long_jobs>` block.

## Non-Goals

- `bound-a-focused-run-and-send-it-without-a-build` (draft): own focused
  seats, a CPU bound and a build-free client. This change reuses the
  precommit's seats and the loop's Mix client.
- Compiles a coder runs outside tests, and the slot's own precommit route.
- Installing the entry: the role change reaches 130 and 178 by a
  `loop_host` converge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-1623`.
- `coding-loop`: ADDED `coding-loop/FR-1660`, `coding-loop/FR-1661`.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  the files gate. Reaches a host by a `loop_host` converge.
- `packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex` and
  `packages/lagrange_loop/lib/mix/tasks/lagrange.focus.ex` (new), `mix.exs`
  (the task's preferred env).
- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` and its fixture
  `packages/lagrange_loop/test/fixtures/loop/prompts/coder_system.txt`.
- Tests: `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs`,
  `packages/lagrange_loop/test/lagrange/loop/focused_tests_test.exs` (both
  new), `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`.

The apps touched are `lagrange_host` and `lagrange_loop`.

## Consumers

- A coder in a loop slot on 130, through `mix lagrange.focus`.
  - Cost: a bundle's send and the seat's compile of the files that differ
    from its last tree; one seat per run.
  - Escape hatch: `GATEHOUSE_LOCAL_ONLY=1` makes the route local, so the
    files run here as `mix test`.
- A lane, through `lagrange-lane-gate REPO files:PATH < BUNDLE`.
  - Cost: one light seat per run.
  - Escape hatch: `precommit-step:NAME` or a precommit as before.
- The check host 178, through the lane gate.
  - Cost: a light seat and its cores while a run lasts, under the same floor.
  - Escape hatch: the floor refuses a run on a busy host; the coder's run
    then goes back to its slot.

## Metric

| Item | Baseline (MEASURED 2026-11-28) | Target |
|---|---|---|
| `mix test` runs coders start on 130 in 40 transcripts | about 140 | under 15 while 178 has idle seats |
