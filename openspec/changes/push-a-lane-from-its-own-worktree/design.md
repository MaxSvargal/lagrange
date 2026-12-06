## Context

The shim picks a route per task: `lagrange.loop` runs here as a local VM (`vm=1`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:259`), every other task runs on a seat over a bundle of the work tree, checked out detached. `Gatehouse.OpenSpec.LanePush` reads the branch with `git symbolic-ref` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:36`), so on a seat it never finds one.

## Decisions

### D1. Reuse the local VM route

`gatehouse.lane.push` joins `lagrange.loop` on the local VM route: `vm=1` for either task, with the same build cache keyed by tree and lock hash (`coding-loop/FR-324`). The command then reads the caller's own repository. Its verdict lookup reads `gatehouse/verdicts.jsonl` under the common git directory, where the shim already appends the seat's verdict rows (`testing/FR-1609`), so a green precommit on the seat is found.

### D2. Nothing else moves

The push stays `LanePush.push/2`'s single `git push` of `HEAD` to `refs/heads/lane/NAME` on `server`; its refusals are unchanged.

## Risks / Trade-offs

- A host with no compiled build for the tree waits for the seat's compile, as `lagrange.loop` does.

## Migration Plan

Converge each loop host.

## Open Questions

None.

## Forward review

### Related changes

- `push-a-lane-by-one-gated-command`: the command this route serves.
- `land-a-green-lane-without-the-orchestrator`: what lands the pushed branch.
- `admit-a-fallback-run-under-a-cpu-ceiling`: the shim's other routes, unchanged.

### Options

Two-way door: Teaching `LanePush` to take a branch from the environment: rejected, the seat cannot push from the caller's repository anyway.

### Load and time budget

One local VM start per hand-back.

### Complexity

One more task name on an existing route.

### Resource bounds

The build cache bounds of `coding-loop/FR-324`.

### Recursion and re-entry

The local VM carries `GATEHOUSE_LOCAL_ONLY=1`, so a `mix` it starts comes back through the shim once (`testing/FR-1616`).

### Failure and degraded mode

As `lagrange.loop`'s route: no build, the seat compiles one first.

### Security and tenancy

The push runs as the caller, with the caller's remote, as on a host without the shim.

### Public interface

None new.

### Observability

The command's own output.

### Second and third step

`land-a-green-lane-without-the-orchestrator` lands the pushed branch; the orchestrator's manual bundle and push go away.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:46`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:259`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:36`.
