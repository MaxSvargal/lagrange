## ADDED Requirements

### Requirement: `coding-loop/FR-2149` - the host's in-flight count includes every repository's live deliveries

A watch SHALL count each live `lagrange-answer-*` unit on its host once toward the machine limit, whatever repository recorded its delivery. A delivery of the watch's own repository SHALL count once, not once as a unit and again as a started delivery.

#### Scenario: another repository's delivery takes room {#coding-loop/FR-2149/S1}
- **GIVEN** a host with a limit of 2, one loop of repository `a` running, and one live delivery unit of repository `b`
- **WHEN** the watch of `a` ticks with an approved change waiting
- **THEN** the tick counts 2 in flight and starts no loop

#### Scenario: an own delivery counts once {#coding-loop/FR-2149/S2}
- **GIVEN** a host with a limit of 3 and one live delivery unit of repository `a`
- **WHEN** the watch of `a` ticks with one approved change waiting and no answer due
- **THEN** the tick counts 1 in flight and starts the change

### Requirement: `coding-loop/FR-2150` - decided answers take the free room before a new start

A watch SHALL NOT start a new loop into room owed to a due delivery of any repository on its host. Deliveries SHALL still start within their repository's `answers` share; the due deliveries past it, and the due deliveries of other repositories whose loops have no live delivery, SHALL hold room that new starts do not take. When a start is held for them, the watch SHALL print `waiting: N decided answers take the free slots first`.

#### Scenario: answers past the share hold the free slots {#coding-loop/FR-2150/S1}
- **GIVEN** a host with four free slots, a profile with `answers: 2`, five decided answers of repository `a` on five loops, and an approved change of `a`
- **WHEN** the watch of `a` ticks
- **THEN** two deliveries start, the change does not start, and the watch prints `waiting: 3 decided answers take the free slots first`

#### Scenario: another repository's due answer holds the last slot {#coding-loop/FR-2150/S2}
- **GIVEN** a host with one free slot, a decided answer of repository `b` whose run waits and whose loop has no live delivery, and an approved change of repository `a`
- **WHEN** the watch of `a` ticks
- **THEN** it starts no loop and prints `waiting: 1 decided answers take the free slots first`

#### Scenario: a busy loop's answer holds nothing {#coding-loop/FR-2150/S3}
- **GIVEN** a host with one free slot and a decided answer of repository `b` whose loop already has a delivery live
- **WHEN** the watch of `a` ticks with an approved change waiting
- **THEN** the change of `a` starts
