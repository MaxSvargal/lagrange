## Why

A lane cannot send `mix gatehouse.mutate` to a lane-gate seat. The heavy-run queue routes a ticket to a remote seat only
when `Gatehouse.HeavyRun.Remote.gate/1` names a gate for its kind, and that function knows four kinds and maps every
other to nil (`lagrange@f76548c73:packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:315` to `:319`). The kind of a
mutation ticket is its first two words, `mix gatehouse.mutate`
(`lagrange@f76548c73:packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:185` to `:188`), so `route/2` stops at
`gate when is_binary(gate) <- Remote.gate(kind)` (`lagrange@f76548c73:packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1011`)
and the run waits for and takes a local seat: on a lane's host, under none of the check host's seat and load rules.

The lane gate has no form a person can use for it either. `lagrange-lane-gate REPO mix:SPEC` takes SPEC only as the
base64 records `lagrange-mix` writes, runs it as a light gate on a bundle sent on stdin, and refuses any other SPEC with
"names no mix command" (`lagrange@f76548c73:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:357`
to `:362`; `deployment/FR-1677`, `openspec/changes/build-and-test-only-on-the-check-host/specs/deployment/spec.md:71`).
A mutation run is not light: it runs the tests of each changed function once per mutant (`verification/FR-023`,
`openspec/specs/mutation-testing/spec.md:53`).

## Evidence

- RESHER change 242 (`pilot-derived-and-declared-checks-on-inventory`), SCR-001, as reported to this lane on
  2026-12-06 (the RESHER tree was not read here): a lane could not run `mix gatehouse.mutate` on the check host;
  `lagrange-lane-gate resher mix:gatehouse.mutate` answered "mix:gatehouse.mutate names no mix command"; the heavy queue
  ran the mutation only locally because `Remote.gate/1` maps the kind `mix gatehouse.mutate` to nil.
- Code at `lagrange@f76548c73`: the lines cited in Why.

Specs and open changes checked first: `verification/FR-020` (mutation runs only when asked,
`openspec/specs/verification/spec.md:183`) and `verification/FR-021` to `FR-028` (`openspec/specs/mutation-testing/spec.md`)
say nothing of where it runs; `testing/FR-1347` (`openspec/changes/route-heavy-runs-to-the-seat-that-finishes-first/specs/testing/spec.md:36`)
routes a heavy run to the seat that finishes it first but only for a kind a seat can run; the draft
`carry-a-runs-switches-to-the-gate-host` carries `--keep-going` and `--files` of a gate that is already routed. No open
draft routes a mutation run.

## What Changes

- **A mutation ticket is routed like any heavy gate (`testing/FR-2059`).** `Remote.gate/1` maps the kind
  `mix gatehouse.mutate` to a mix gate whose SPEC holds the ticket's whole argument list (`--base`, `--module`,
  `--file`, `--function`), so `testing/FR-1347` may place it on a remote seat, which receives the tree as a bundle as a
  routed precommit does.
- **The lane gate admits that mix gate as a heavy run.** `lagrange-lane-gate` gives a mix gate whose command is
  `gatehouse.mutate` a heavy seat, under the measured-cost admission, the class and the `--fallback` refusals a
  `step:NAME` run gets, instead of a light seat; its output and the files it changed (the task records of
  `verification/FR-025` and `FR-026`) come back as a mix gate's do.
- **The refusal says what to send.** A `mix:` gate whose SPEC is not base64 is refused naming the form it expects and,
  for `mix:gatehouse.mutate`, that a mutation run goes through `mix gatehouse.mutate` with a heavy seat configured.

## Non-Goals

- Making mutation part of any gate: `verification/FR-020` stands; this only changes where an asked run executes.
- Other unrouted kinds (`mix test`, `mix gatehouse.flake`): each gets its own change once a lane asks for it.
- Carrying `--keep-going` and `--files` of routed steps: the draft `carry-a-runs-switches-to-the-gate-host`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-2059` (added).

## Metric

- Share of `mix gatehouse.mutate` tickets of a repository with remote seats that ran on a lane-gate seat, from the
  heavy queue's settled tickets. Baseline 0 (2026-12-06, every one local). Target: every ticket a free remote seat
  could take.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex` (`gate/1`, the sent arguments).
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (heavy admission of a mutation mix gate,
  the refusal text); hosts take it at their next converge of the `lane_gate` tag.
- Users: a lane on a loop host asks for a mutation run and gets it on the check host with no new command; no lane
  loses the local run while no remote seat is configured.
