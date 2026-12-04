## Why

The owner's standing rule of 2026-12-04: a prepush, the full gate ladder or
the full suite, is started only by a loop's train or main verdict (the
runner, never an agent turn inside the loop) and by the orchestrator (the
person or the orchestrator's train tooling). Lanes, coder, planner and
reviewer turns and every other agent session are refused. Today only a PATH
shim in front of the lanes enforces it; `mix prepush`
(`packages/gatehouse/lib/gatehouse/gates.ex:906`), `mix gatehouse.lanes` and
`lagrange-lane-gate REPO prepush`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1587`)
run for anyone who calls them, and the lane protocol and the gate docs still
tell lanes to run a prepush.

## What Changes

- **Gatehouse refuses an agent's prepush** (`gates/FR-1580`). `mix prepush`
  (`mix gatehouse.run prepush`) and a standalone full-suite
  `mix gatehouse.lanes` (no arguments, or only `--full`) exit 77 under
  `GATEHOUSE_ACTOR=agent` unless `GATEHOUSE_PREPUSH_BY` names a grant holder
  (`loop-train`, `loop-verdict` or `orchestrator`). `GATEHOUSE_LOOP=1` is no
  grant. The refusal says what to run instead and that the train runs the
  one prepush. A person (actor unset or any other value) is never refused.
- **The lane gate refuses an ungranted prepush** (`deployment/FR-2023`).
  `lagrange-lane-gate REPO prepush`, `step:gatehouse.lanes` and a `mix:SPEC`
  whose task is `prepush`, `gatehouse.lanes` or `test.lanes` (the full suite)
  exit 77, starting nothing, unless the request carries `--grant=HOLDER` or,
  for a mix gate, `GATEHOUSE_PREPUSH_BY=HOLDER` in the spec's environment.
  `Gatehouse.HeavyRun.Remote` passes the caller's grant as `--grant`; the
  orchestrator's `lagrange-trainq` passes `--grant=orchestrator`. The main
  and train classes keep working for the holders.
- **The runner holds the grant, an agent turn never does**
  (`coding-loop/FR-2018`). `Lagrange.Loop.Gate.check/4` sets
  `GATEHOUSE_PREPUSH_BY` for a prepush (`loop-train` for staging,
  `loop-verdict` for the runner's finish grade); a coder, planner or reviewer
  turn's environment unsets it.
- **Docs**: the lane protocol skill, its references and `docs/agents` say
  that lanes and agents never run a prepush, that a lane hands back with
  `prepush=skipped`, and that the train or the loop runs the one prepush.
  Every instruction telling a lane or an agent to run one is removed.

## Impact

- Code: `packages/gatehouse` (`Gatehouse.PrepushGrant`, `Gatehouse.Gates`,
  `Gatehouse.Tests.Lanes`, `Gatehouse.HeavyRun.Remote`),
  `packages/lagrange_host` (`lagrange-lane-gate`, `lagrange-trainq`),
  `packages/lagrange_loop` (`Lagrange.Loop.Gate`, `Lagrange.Loop.Runner`,
  `Lagrange.Loop.Agent.Cli`).
- Docs: `packages/gatehouse_openspec/priv/claude_plugin/skills/*`,
  `docs/agents/gates.md` and the testing pages that tell a lane to prepush.
- The lane `mix` shim on the lane host may stay; it is replaced in effect by
  these refusals.
- The orchestrator lands this as a hotfix, without a prepush.
