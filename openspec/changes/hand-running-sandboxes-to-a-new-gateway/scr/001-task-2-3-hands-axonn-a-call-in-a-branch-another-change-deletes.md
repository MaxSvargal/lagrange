# SCR-001: task 2.3 puts the adoption call in an Axonn branch another change deletes

Recommended: accept the proposed text: `gateway_adopt` is called from Lagrange's `gateway-switch.sh`, in the branch that now prints the next-deploy line, landed by whichever of this change and `encapsulate-the-sandbox-libraries` merges second; Axonn needs no change in its tree; behaviour NO.

Status: decided
Decision: accepted as proposed (orchestrator, standing permission 1, 2026-11-06); see `## Decision`.
Covers: openspec/changes/hand-running-sandboxes-to-a-new-gateway/tasks.md#2.3

## Trigger

Signature: contradiction
Criterion: `openspec/changes/hand-running-sandboxes-to-a-new-gateway/design.md#D3`
Iterations affected: 0 (found in a planning review before task 2.3 ran)
Cost to date on this criterion: $0.00

## Current text

`tasks.md:9`:

> - [ ] 2.3 Hand Axonn the call in `ops/host/deploy.sh --gateway` as a
> change in its tree; verify by Axonn's deploy script test with fixture
> directories, not on a host.

`design.md`, D3:

> Until `keep-one-copy-of-the-tooling` gives `host.deploy` a gateway
> hook, the call sits in Axonn's `ops/host/deploy.sh`, handed over as a
> change in Axonn's tree. `gateway_adopt` lives in Lagrange's
> `gateway.sh`, which that script already sources, so the hook later
> moves one line.

`proposal.md:30` (Impact) and `:47` (Consumers) say the same of
Axonn's `--gateway` step.

## Why the loop cannot satisfy it

`encapsulate-the-sandbox-libraries` (in-progress, on `lane/land-all`
ab300360a, not yet on `main` c30956dd0) lifts the gateway step into
Lagrange first. Its task 4.1 (done, 5adf2cf9e) adds
`packages/lagrange_host/priv/bin/gateway-switch.sh` and `mix
host.gateway`. Its task 5.1 deletes Axonn's `ops/host/deploy.sh
--gateway`; `design.md:129` maps the branch to `mix host.gateway`.

Task 2.3 would add a call to the branch task 5.1 deletes. The call would
then either vanish with the branch or have to be carried over by an Axonn
lane that does not know about it. The line D3 expects to move later
already has its home: `gateway-switch.sh:78` to `:81` on `lane/land-all`
is the "next deploy" branch D2 names:

```sh
if [ "$adopted" = 0 ]; then
	say "$locked: up; the platform's $before sandboxes move to it at the next deploy"
	exit 0
fi
```

`keep-the-gateway-and-product-compatible` met the same conflict for
`gateway_compatible` and re-pointed its task 2.4 at `gateway-switch.sh`,
"in whichever of the two changes merges second" (592f665c0). Task 2.3
should follow the same rule.

## Fault layer

Plan

D3 was written before `encapsulate-the-sandbox-libraries` placed the
gateway step in Lagrange. The requirement (`deployment/FR-225`) is
unchanged; only where the call lives moves.

## Proposed replacement

Task 2.3:

> - [ ] 2.3 In `packages/lagrange_host/priv/bin/gateway-switch.sh`, which
> `encapsulate-the-sandbox-libraries` adds and whose task 5.1 deletes
> Axonn's `ops/host/deploy.sh --gateway`, call `gateway_adopt` in the
> branch that now prints the next-deploy line, and write `degraded` when
> it moves fewer than it found. Land it in whichever of the two changes
> merges second. Verify `deployment/FR-225/S3` against
> `gateway-switch.sh` with a stub release command and a failing probe;
> oracle: the stub records no call.

D3:

> ### D3. The call lives in the platform's gateway step
>
> `encapsulate-the-sandbox-libraries` moves the gateway step into
> `lagrange_host` as `gateway-switch.sh` behind `mix host.gateway`, and
> deletes Axonn's `--gateway` branch. The call to `gateway_adopt` sits in
> `gateway-switch.sh`, so Axonn and Reelsberry take it through their
> Lagrange pin and neither tree changes.

`proposal.md` Impact: replace the Axonn line with "`lagrange_host`:
`priv/bin/gateway-switch.sh` calls `gateway_adopt` where it now prints
the next-deploy line." Consumers: "Axonn's gateway step gains the call
through its pin". Non-Goals: drop the `--gateway` lifting item, which
`encapsulate-the-sandbox-libraries` now does.

## Behavior change?

**NO**

The same function runs at the same point of the same step, after a
passing probe on a host whose gateway was not active. Only the file
holding the step differs. Axonn gets adoption when its pin carries both
changes rather than through an edit in its own tree; until then its
`--gateway` branch behaves as it does today.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml (`deployment/FR-225/S3` keeps
      `test/gateway_adopt_script_test.exs` in `lagrange_host`)
- [ ] specs/
- [x] tasks.md (regenerate, do not hand-patch): task 2.3
- [x] design.md: D3
- [x] proposal.md: Impact, Non-Goals, Consumers
- [ ] tests

## Alternatives considered

- Keep 2.3 and add the call to Axonn's branch now. Rejected: task 5.1
  of `encapsulate-the-sandbox-libraries` deletes that branch, and the
  call would be lost or carried over by hand.
- Wait for `keep-one-copy-of-the-tooling` tasks 3.1 and 4.3, which make
  `--gateway` a `host.deploy` hook. Rejected here: that change plans the
  same lift as `encapsulate-the-sandbox-libraries` and the two overlap.
  Reconciling them is a separate decision, and `gateway-switch.sh` is the
  step that exists on a lane today.

## Decision

Decided 2026-11-06: accepted as proposed (orchestrator, standing
permission 1: behaviour NO). Applied to tasks.md 2.3, design.md D3 and
Migration Plan step 2, and proposal.md Impact, Non-Goals and Consumers.
The overlap with keep-one-copy-of-the-tooling 3.1 and 4.3 stayed open
here; keep-one-copy-of-the-tooling SCR-001 (2026-11-06) settles it:
that change gives the lift to encapsulate-the-sandbox-libraries.
