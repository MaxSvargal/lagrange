# SCR-001: the brief prints every waiting row until it reaches its cap, and a critical item twice

Status: accepted

Recommended: accept; the brief groups the critical and the waiting items at every size, three examples to a group, prints nothing twice and names every ask of a person.

<!-- Written by the agent that detected the problem (lane lgqueue-1224). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-196`, `coding-loop/FR-196/S5`, `coding-loop/FR-196/S9`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> past it each section
> SHALL drop its oldest rows and end with `+N more: <command>`, except the
> critical items, the items that wait and the open `plan` entries, which
> SHALL be grouped: the critical by the class of their key, the waiting by
> addressee and kind, each group with its newest rows cut to one line and a
> `+N more` line that counts the others and names the command that lists
> them.

## Why the loop cannot satisfy it

The orchestrator's brief on RESHER held 507 waiting items. The lane's order
asks for at most three examples of a kind, the full list only in `inbox`, no
item twice, and every ask of a person named by its key. The text above groups
only a body over the cap, fills the cap with rows, keeps a critical item in
both the critical and the waiting section, and lets a person's ask disappear
into a count. Both cannot hold.

## Fault layer

Spec. The code can do either; the text describes the older one.

## Proposed replacement

> past it each section SHALL drop its oldest rows and end with
> `+N more: <command>`, except the open `plan` entries, which SHALL be
> grouped. At every size the critical items SHALL be grouped by the class of
> their key and the other waiting items by addressee and kind, each group with
> at most its three newest rows, one for `hold-expired:`, cut to one line past
> the cap, and a `+N more` line that counts the others and names the command
> that lists them. The `+N more` line of a group of a person's asks SHALL also
> name each ask it leaves out by its key or short id. No item SHALL be printed
> in both sections.

`coding-loop/FR-196/S9` then also covers: 500 waiting items, among them asks
of a person, stay within 8192 bytes and each of those asks is named once.

## Behavior change?

**YES**

A short brief no longer lists more than three items of one kind.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-196/S9` (written with this request)

## Alternatives considered

- Group only past the cap, as today: a brief just under it still spends 8 KB on rows nobody acts on.
- Count a person's asks without names: the orchestrator would need a second command to learn what the person must answer.

## Decision

By: orchestrator, under the owner's standing grant 12 of 2026-11-13
Date: 2026-12-24
Rationale: Every ask of a person stays named and the full list stays in inbox; the brief stays readable with 500 waiting items.
