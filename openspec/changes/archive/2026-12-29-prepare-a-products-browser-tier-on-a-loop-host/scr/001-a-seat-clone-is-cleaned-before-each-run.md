# SCR-001: a prepush seat clone is cleaned before each run, so a converge cannot prepare its browser tier

Status: accepted

Recommended: prepare a seat clone's browser tier at the start of each prepush run, after `mix deps.get`, with the same helper and stamps the converge uses for the loop checkout.

## Trigger

Signature: unsatisfiable
Criterion: `deployment/FR-358`
Iterations affected: task 2.1
Cost to date on this criterion: $0.00

## Current text

> For such a row the `loop_host` role SHALL, as each loop account and in the
> loop checkout and every prepush seat clone, run `npm ci` in that directory ...

## Why the loop cannot satisfy it

Seat clones are cloned `--no-checkout`, and every prepush run starts with
`git checkout --detach SHA` and `git clean -fdx -e deps -e _build`. A
converge finds no `assets/package-lock.json` in a seat, and whatever it
installed would be removed by the next run's clean. Implemented exactly as
written, the browser tier would never be present when a seat's tests run.

## Fault layer

Spec

## Proposed replacement

> For such a row the `loop_host` role SHALL, as each loop account, in the loop
> checkout at converge and in every prepush seat clone at the start of each
> prepush run after `mix deps.get` (the run's `git clean` keeps that
> directory's `node_modules`), run `npm ci` ...

## Behavior change?

**NO**

The outcome the proposal names is unchanged: a seat's tests find the
installed Playwright package and its pinned browser. Only the moment the
seat is prepared moves from converge to the run, which the current text
cannot achieve. Scenarios S1 to S5 are unchanged.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [x] specs/deployment/spec.md (the sentence above)
- [ ] contract.yaml (no change: the scenarios are unchanged)
- [x] tasks.md (task 2.1 already names the run-time step)

## Alternatives considered

- Keep the converge step and exclude `assets/node_modules` from the clean.
  Rejected: the seat has no checkout at converge time, so there is no lock
  file to install from.

## Decision

By: orchestrator (standing permission 1, ~/.claude/standing-permissions.md)
Date: 2026-11-13
Rationale: corrects text that cannot be met to the behaviour that meets its intent; no observable change for the product.
