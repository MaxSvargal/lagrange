## Why

Every gate run of the Lagrange loop on 217 asks the ci seat `check` over
ssh first and logs `check not answering (answered exit 255: ssh: Could
not resolve hostname check)`, then runs here. 217 is the check host
itself, so there is no other machine to move the run to: the ask only
costs its ssh timeout and a false line in each route reason.

Two gaps cause it. `ci: [seats: [check: [host: "check"]]]` in
`.gatehouse.exs` names a host alias that resolves on no machine of the
fleet (not on 217, not on the Mac). And `Gatehouse.HeavyRun.Remote`
drops a seat on this machine only for `heavy:` seats (`testing/FR-1452`,
`configured/2`); `ci_configured/1` keeps it (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:63`).

## Evidence

- MEASURED 2026-12-02 on 217: `~/loops/_loop/gates/c19a711d-precommit-56327ff.log`
  line 1 reads `route mix precommit: local 397393.fornex.cloud ... check
  not answering (answered exit 255: ssh: Could not resolve hostname
  check)`; every gate_run of loops 77ae48c2 and c19a711d routes `local`.
- `getent hosts check` on 217 and `ssh -G check` on the Mac both leave
  the name unresolved.
- `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`: `ci_configured/1`
  has no `this_machine/0` reject; `configured/2` has it.

## What Changes

- **A ci seat on this machine is the local seat** (`testing/FR-1650`):
  `ci_seats/1` drops a seat whose host is this machine, as `seats/1` does.
- **An unresolvable seat is dropped once, named** (`testing/FR-1651`): a
  seat whose host resolves through neither the hosts file nor DNS is left
  out at config read, with one line naming the seat and the fix, instead
  of an ssh ask per gate run.

## Non-Goals

- Moving 217's gate runs to another machine: 217 is the check host.

## Capabilities

### Modified Capabilities

- `testing`: `testing/FR-1650`, `testing/FR-1651` (added).

## Metric

- Gate runs on the check host whose route names a ci seat `not
  answering` because of its own name: every run on 2026-12-01; target 0,
  falsified by one such route line (`testing/FR-1650/S1`).

## Impact

- gatehouse: `heavy_run/remote.ex`; `.gatehouse.exs` `ci:` row may name
  the check host by its hosts-file name.
