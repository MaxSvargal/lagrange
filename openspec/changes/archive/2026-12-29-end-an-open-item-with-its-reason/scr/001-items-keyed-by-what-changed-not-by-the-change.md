# SCR-001: four criteria of open changes key or keep an item past the change it is about

Status: proposed

Recommended: accept the four replacements as written; the code and tests of tasks 1.1 to 1.3 already hold them.

## Trigger

Signature: repeat-gap
Criterion: coding-loop/FR-344, coding-loop/FR-10012, coding-loop/FR-10303, coding-loop/FR-611
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> `coding-loop/FR-344`: it SHALL open one inbox item [...] and SHALL NOT open a second item for the same claim.

> `coding-loop/FR-10012`: At each tick the watch SHALL keep one open `handback:BRANCH` alert item, for the orchestrator, for each hand-back older than 30 minutes, announced once, and SHALL close it once the branch is held by `origin/main` or gone. (S2: the first run opens one `handback:lane/fix-1` item.)

> `coding-loop/FR-10303`: Each health pass SHALL close, in one update, every open `wait`, `notice` and `run_ended` item opened more than 48 hours before, with `closed_as` `expired`.

> `coding-loop/FR-611/S4`: WHEN the watch ticks twice THEN one `claim_lapsed` event names `idle`, one inbox item of FR-344 names C, and the second tick adds neither.

## Why the loop cannot satisfy it

A claim refreshed and lapsed again is a new claim, so FR-344 allows one item per lapse and none ends. FR-10012 opens one item per branch, so a change handed back three times asks three times for one act. FR-10303 closes by age only. FR-611/S4 and FR-344/S1 read the item after a second tick, when the loop has started the change on its own claim and nobody has anything left to do. Each contradicts `coding-loop/FR-12295`, one open item per change and cause, closed when the cause ends.

## Fault layer

Spec. The code followed the text.

## Proposed replacement

> FR-344: it SHALL keep one open inbox item per change, addressed to the orchestrator, naming the change, the holder, its host and the time of the last refresh of the newest lapse, and SHALL close it when the change is claimed again.

> FR-10012: At each tick the watch SHALL keep one open `handback:CHANGE` alert item, for the orchestrator, for each change with a hand-back older than 30 minutes, naming its newest branch first and its older ones, and SHALL close it once every such branch is held by `origin/main` or gone. (S2: the first run opens one `handback:fix-it` item.)

> FR-10303, added: Each health pass SHALL also close the items `coding-loop/FR-12295` names.

> FR-611/S4 and FR-344/S1: the first tick opens the one item; once the loop has started the change, the second tick closes it with `closed_as` `cleared` and adds neither an event nor an item.

## Behavior change?

**YES**

Several items on one change become one, and items close before 48 hours.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md
- [ ] tests for coding-loop/FR-344, coding-loop/FR-611 and coding-loop/FR-10012 (written)

## Alternatives considered

Keep the keys and fold only in the inbox's print: rejected, the store's counts, the waits and the brief would still carry every copy.

## Decision

By:
Date:
Rationale:
