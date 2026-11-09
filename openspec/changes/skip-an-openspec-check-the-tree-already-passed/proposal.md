## Why

Over 83 lane transcripts on 2026-11-09, `mix openspec.check` ran 323
times for 4.1 h of tool time, about 46 s a call: more than
`mix precommit` (3.5 h over 190 calls). `precommit` returns at once on
a tree it passed (`testing/FR-1113`); `openspec.check` has no such
verdict, and reruns every check on a tree nothing changed. On this tree
two checks took 18 of its 29 s: `change files` ran three `git` calls
per open change (181 changes), and the agent-approval part of
`openspec.status.check` ran five per approved change (120), though
only a `.openspec.yaml` the diff touches can differ from the base.

## What Changes

- A green `mix openspec.check` records an `openspec.check` verdict on
  the working-tree hash, the check build, the fork commit and the actor,
  in the verdict record `precommit` uses; a rerun that matches all four
  returns at once
  (`testing/FR-1172`).
- `--all` ignores the verdict and runs every check. `mix prepush` and
  `.githooks/pre-push` run `mix openspec.check --all`
  (`testing/FR-1112`).
- `change files` lists the open changes with one `git ls-files`.
- The agent-approval part of `openspec.status.check` reads only the
  `.openspec.yaml` files the branch's diff touches.
- Every other check keeps reading the whole tree; design.md tables
  each check's scope and why.

## Non-Goals

- Running the checks side by side.
- Changing what any check finds.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1172`, modifies `testing/FR-1112`.

## Impact

- `ops`: `Mix.Tasks.Openspec.Check`, the `prepush` step list in
  `Ops.Gates`, `.githooks/pre-push`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.ChangeFiles`,
  `Gatehouse.OpenSpec.Status`.
- `gatehouse`: the `Gatehouse.Verdicts` moduledoc names the new gate.

## Consumers

- Every lane agent that runs `mix openspec.check` while it works.
  Cost: one `git write-tree` per call, about 0.1 s.
  Escape hatch: `mix openspec.check --all`.
