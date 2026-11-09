# SCR-001: the platform has no magic-link sign-in to keep on or switch off

Status: accepted

## Trigger

Signature: contradiction
Criterion: accounts/FR-059/S2
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> A product declaration MAY list its sign-in methods (`:password`,
> `:passkey`, `:magic_link`) ...

> - **WHEN** a person signs in with a magic link
> - **THEN** a session starts as it does today

## Why the loop cannot satisfy it

`Lagrange.Accounts.User` declares the `password`, `remember_me` and
`passkey` strategies only. No magic-link strategy, route or sign-in
action exists, so "signs in with a magic link ... as it does today"
describes nothing the platform does today, and no test can drive it.
Adding a magic-link strategy is a new sign-in method with its own mail,
token and threat model, which this change does not propose.

## Fault layer

Spec

The requirement names a method the platform does not have; the code
cannot make the scenario true without adding a sign-in method.

## Proposed replacement

> A product declaration MAY list its sign-in methods (`:password`,
> `:passkey`) and whether a person may register without an invitation.

> #### Scenario: no list keeps every method on {#accounts/FR-059/S2}
> - **GIVEN** a product that lists no sign-in methods
> - **WHEN** a person signs in with a password, and the passkey sign-in route is asked for a challenge
> - **THEN** a session starts as it does today, and the passkey route answers as it does today

## Behavior change?

**NO**

No magic-link sign-in exists, so removing it from the list changes
nothing a person can do. Meanwhile the declaration accepts `:magic_link`
in the list and ignores it, so a product written against the current
text compiles.

## Blast radius

contained
Capabilities affected: accounts

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/accounts/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for accounts/FR-059/S2

## Alternatives considered

- Add a magic-link strategy in this change: rejected, it is a new way in
  with its own mail and token rules, larger than the change and outside
  its proposal.
- Drop `:magic_link` from the option type now: rejected until the spec
  is amended, since a product following the current text would stop
  compiling.

## Decision

By: the orchestrator as reviewer
Date: 2026-11-05
Rationale: accepted by the orchestrator as reviewer, 2026-11-05. Applied to
`specs/accounts/spec.md`; `contract.yaml` lists no `:magic_link`.
