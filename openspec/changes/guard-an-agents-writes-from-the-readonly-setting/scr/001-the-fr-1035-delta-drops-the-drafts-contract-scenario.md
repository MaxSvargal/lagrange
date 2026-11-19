# SCR-001: the FR-1035 delta drops the draft's contract scenario

Status: accepted

## Trigger

Signature: delta-behind-living-spec
Criterion: specs/gates/spec.md, MODIFIED `testing/FR-1035`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> An agent's write to a change's `contract.yaml` SHALL be
> refused by the plugin's write guard (`verification/FR-1311`) under the
> checkout's `readonly:` setting, with a message naming the SCR template,
> and the checkout's own settings SHALL register no other hook for it.
>
> #### Scenario: a contract write {#testing/FR-1035/S1}
> - **GIVEN** a Lagrange checkout with its settings, a `readonly:` setting that holds `openspec/changes/*/contract.yaml`, and an agent session

## Why the loop cannot satisfy it

`let-an-agent-write-a-drafts-contract` modifies the same requirement: a
draft's contract is the agent's to write (`verification/FR-1342`), and it
adds `testing/FR-1035/S3`. Once it is archived, this change's MODIFIED
block omits S3, and `openspec validate --type change` refuses it ("omits
scenario(s) the current spec still has"). Archived as written, it would
also take back the draft exception the owner approved.

## Fault layer

Spec

## Proposed replacement

> An agent's write to a change's `contract.yaml` SHALL be
> refused by the plugin's write guard (`verification/FR-1311`) under the
> checkout's `readonly:` setting, with a message naming the SCR template,
> unless the change is a draft by `verification/FR-1342`, and the
> checkout's own settings SHALL register no other hook for it.
>
> #### Scenario: a contract write {#testing/FR-1035/S1}
> - **GIVEN** a Lagrange checkout with its settings, a `readonly:` setting that holds `openspec/changes/*/contract.yaml`, an agent session, and the change `x` at `status: approved`
>
> #### Scenario: a draft's contract write {#testing/FR-1035/S3}
> - **GIVEN** a Lagrange checkout with its settings, a `readonly:` setting that holds `openspec/changes/*/contract.yaml`, an agent session, and the change `x` at `status: draft` in the working tree and absent from `HEAD`
> - **WHEN** the agent writes `openspec/changes/x/contract.yaml`
> - **THEN** the write guard passes the write

## Behavior change?

**NO**

It keeps the behaviour `let-an-agent-write-a-drafts-contract` already
specifies and lands; this change only moves the refusal into the write
guard.

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [ ] design.md
- [ ] tasks.md
- [ ] contract.yaml
- [x] specs (testing/FR-1035 as above)

## Alternatives considered

- Leave the delta and archive `let-an-agent-write-a-drafts-contract`
  later: rejected, the two changes would still meet when this one is
  archived, and it would drop S3 then.

## Decision

By: person (~/.claude/standing-permissions.md items 1 and 13)
Date: 2026-11-19
Rationale: accepted as proposed. Rebases the delta onto the approved draft
exception; applied to specs/gates/spec.md.
