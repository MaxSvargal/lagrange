# SCR-001: two changes lift Axonn's `--gateway` step into the platform

Recommended: accept the proposed text: this change gives way, `encapsulate-the-sandbox-libraries` owns the lift as `mix host.gateway` (task 4.1 done, task 5.1 deletes Axonn's branch), and `host.deploy` hooks no longer cover `--gateway`; behaviour NO.

Status: decided
Decision: accepted as proposed (orchestrator, standing permission 1, 2026-11-06); see `## Decision`.
Covers: openspec/changes/keep-one-copy-of-the-tooling/tasks.md#4.3

## Trigger

Signature: contradiction
Criterion: `deployment/FR-124`, `deployment/FR-091`
Iterations affected: 0 (found in a planning review; neither task has run)
Cost to date on this criterion: $0.00

## Current text

`design.md`, D3:

> `host.deploy` runs `ops/host/hooks/<point>.sh` when present, at
> `before_release`, `after_release` and `converge`, and passes declared
> options. Axonn's `--gateway`, checkout, `lagrange-pin.sh` and role
> converge become hooks.

`proposal.md:12`:

> `host.deploy` takes hooks for Axonn's `--gateway`, checkout and role
> converge, rather than a 254-line fork of a 128-line script.

Tasks 3.1 ("Add hooks to `host.deploy`") and 4.3 ("Move its deploy
changes to hooks") carry this out.

## Why the loop cannot satisfy it

Refs read on 2026-11-06:

- `main` c30956dd0: this change is `approved`; no task is checked.
  `encapsulate-the-sandbox-libraries` is not on `main`.
- `lane/land-all` ab300360a: `encapsulate-the-sandbox-libraries` is
  `in-progress`. Its task 4.1 is checked (5adf2cf9e): it adds
  `packages/lagrange_host/priv/bin/gateway-switch.sh` from Axonn's branch
  and `mix host.gateway`, verified by `deployment/FR-233/S1` in
  `test/host_gateway_test.exs`. Its task 5.1 deletes Axonn's
  `ops/host/deploy.sh --gateway`; its `design.md:129` maps the branch to
  `mix host.gateway`.
- `origin/main` 2af330254: this change is `draft`, the other
  `in-progress`.
- No ref carries work for this change's tasks 3.1 or 4.3: no branch or
  remote has `before_release` under `packages/`, or 3.1 or 4.3 checked.
  `lane/tooling` (dec7434aa, 2026-11-02) marked the change in progress
  and is deferred.

Both changes would then lift the same step. Whichever lands second finds
the Axonn branch already gone or already hooked, and two homes for one
step is the copy this change exists to remove.

The hook path also cannot carry this step as written. The three hook
points run inside `host.deploy`, and `deployment/FR-091` says "A
platform deploy SHALL NOT restart the gateway. A gateway upgrade SHALL
be a separate operator step." `mix host.gateway` is that separate step;
a `--gateway` hook would have to be one `host.deploy` never runs on its
own, which no hook point in D3 is.

## Fault layer

Plan

D3 was written before `encapsulate-the-sandbox-libraries` placed the
gateway step in `lagrange_host`. `deployment/FR-124` is unchanged: a
product still extends the deploy without copying it, for checkout,
`lagrange-pin.sh` and role converge.

## Proposed replacement

`design.md`, D3:

> `host.deploy` runs `ops/host/hooks/<point>.sh` when present, at
> `before_release`, `after_release` and `converge`, and passes declared
> options. Axonn's checkout, `lagrange-pin.sh` and role converge become
> hooks. Axonn's `--gateway` is not a hook: `deployment/FR-091` keeps the
> gateway out of a deploy, and `encapsulate-the-sandbox-libraries` lifts
> it as `mix host.gateway`, deleting Axonn's branch in its task 5.1.
> Rejected: templating the script per product, which hides what runs.
> Task 3.1 proves this on Axonn's diff without the `--gateway` branch.

`proposal.md:12`:

> **A product's deploy extends the package's.** `host.deploy` takes
> hooks for Axonn's checkout and role converge, rather than a fork of
> the package's script. The gateway step is
> `encapsulate-the-sandbox-libraries`' `mix host.gateway`.

Task 4.3:

> - [ ] 4.3 Move its deploy changes other than `--gateway` to hooks;
> verify a dry run on a staging host or, failing that, a side-by-side
> trace of commands, and take the first production deploy only on its
> owner's go-ahead. Oracle: no hook names `gateway`, and the trace runs
> no gateway command.

## Behavior change?

**NO**

No host behaviour changes. Today the gateway switch is Axonn's
separate `deploy.sh --gateway`; after both changes it is the separate
`mix host.gateway`, by `encapsulate-the-sandbox-libraries` alone. This
SCR only removes a plan to also make it a deploy hook, which never ran.
`deployment/FR-124`'s text and scenarios are unchanged.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/ (`deployment/FR-124` names no gateway)
- [x] tasks.md (regenerate, do not hand-patch): task 4.3
- [x] design.md: D3, and its "+67/-193" figure, which counted the
      `--gateway` lines
- [x] proposal.md: line 12
- [ ] tests

## Alternatives considered

- `encapsulate-the-sandbox-libraries` gives way, and `--gateway` becomes
  a `host.deploy` hook. Rejected: its task 4.1 is done and tested on a
  lane, this change has no work on any ref, and a hook inside a deploy
  contradicts `deployment/FR-091`.
- Keep both and land whichever merges first. Rejected: the second then
  re-plans against a deleted or moved step, and two changes keep a claim
  on one step until both close.

## Decision

Decided 2026-11-06: accepted as proposed (orchestrator, standing
permission 1: behaviour NO). `--gateway` leaves this change's hooks:
applied to `design.md` D3 (the hook list, and task 3.1's proof now
counts Axonn's diff without the `--gateway` branch), `proposal.md:12`
and task 4.3, which gains its oracle. `encapsulate-the-sandbox-libraries`
alone owns the lift as `mix host.gateway`. `deployment/FR-124` and
`contract.yaml` are unchanged.
