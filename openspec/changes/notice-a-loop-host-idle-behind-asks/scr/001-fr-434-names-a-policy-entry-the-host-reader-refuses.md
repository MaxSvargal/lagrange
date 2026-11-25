# SCR-001: `coding-loop/FR-434` names a policy entry the reader of `coding-loop/FR-365` refuses

Status: accepted

Recommended: accept; the grant is an `answer` entry of the form the policy reader already takes, triggered by the item's kind and shape.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-434` against `coding-loop/FR-365`
Iterations affected: task 4.1 of this change
Cost to date on this criterion: none; nothing was built

## Current text

> `coding-loop/FR-434` (`openspec/changes/notice-a-loop-host-idle-behind-asks/specs/coding-loop/spec.md`): "look up the host's policy file (`coding-loop/FR-365`, `/etc/lagrange/steward.exs`) for an entry `{:answer_cause, REPO, SHAPE, %{answer: TEXT}}` whose SHAPE equals the item's top cause shape and whose TEXT is one of the options the cause's asks list."

> design D4: "`Lagrange.Loop.Policy.read/1` parses the file of the steward's D1" and "The host policy file ... is not read by any code yet."

## Why the loop cannot satisfy it

The reader landed first, as `Lagrange.Loop.Steward.Policy`
(`packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex:17-19`): the
file is a keyword list of `caps:`, `allow:` and `wakes:`, each entry of
`allow:` is a keyword list of `id:`, `action:`, `repo:`, `trigger:` and
`limits:`, and an entry of any other form makes the whole file an error, on
which the steward allows nothing. A host that writes the tuple of FR-434
into that file turns off every grant of its steward. A second reader of
the same file would refuse the file the first one takes.

Second, no ask records its options. A run holds only the text of its ask
(`packages/lagrange_loop/lib/lagrange/loop/store/task_run.ex`), so "one of
the options the cause's asks list" has nothing to read. The options of an
inbox item are `data["options"]`
(`packages/lagrange_loop/lib/lagrange/loop/decide.ex`), which nothing on
main writes for an ask. The same holds for the recommended answer of
`coding-loop/FR-431`: the item shows one when an ask's item records it.

## Fault layer

Spec

## Proposed replacement

> `coding-loop/FR-434`, first sentence: "`mix lagrange.loop react` SHALL, for each open `host_idle` item of its repository, look up the host's policy (`coding-loop/FR-365`) for an entry of action `answer` for that repository whose trigger holds `kind: "host_idle"` and the item's top cause shape under `shape:`, and whose `limits:` give `answer:` a text that, when the asks' items record options, is one of them."

## Behavior change?

**YES**

The grant is written in another form, and an ask that records no options
accepts the granted answer. Nothing on main has the old behaviour.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md (this change: `coding-loop/FR-434` and S1, S3)
- [x] design.md D4 (reuse `Lagrange.Loop.Steward.Policy`)
- [x] tasks.md 4.1

## Alternatives considered

- Teach the policy reader the tuple as well. Rejected: two forms for one
  grant, and the audit of the steward reads entry ids the tuple lacks.
- Keep the grant in a file of its own. Rejected: the owner's grants stay
  in one file.

## Decision

By: person
Date: 2026-11-25
Rationale: The grant stays one entry of the policy file the host reader takes.
