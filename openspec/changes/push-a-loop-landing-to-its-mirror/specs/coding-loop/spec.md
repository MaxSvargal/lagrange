## ADDED Requirements

### Requirement: `coding-loop/FR-1545` - A loop host pushes its landings to its mirror

The host profile SHALL take `push:`, the `loop_host` role SHALL write it from the account row,
`true` by default when `origin` is the host's own mirror, and a loop under a profile with
`push: true` SHALL push each landing to the mirror as it lands.

#### Scenario: A landing on a host with its own mirror {#coding-loop/FR-1545/S1}

- **WHEN** a loop lands a change under a profile with `push: true` and `origin` is a path on the host
- **THEN** the `landed` event records `pushed=true` and the mirror's `main` is the landing merge

### Requirement: `coding-loop/FR-1546` - Unpushed landings do not block the next landing

A loop's landing prepush SHALL accept a local base ahead of the mirror when every commit ahead
belongs to a `landed` merge this host's loops recorded with `pushed=false`, and the next push
SHALL carry them; it SHALL refuse any other commit ahead.

#### Scenario: A push failed once {#coding-loop/FR-1546/S1}

- **WHEN** one landing recorded `pushed=false` and another loop's landing prepush starts
- **THEN** the prepush runs on the local base, and the second landing's push moves the mirror past both merges

#### Scenario: A hand commit ahead {#coding-loop/FR-1546/S2}

- **WHEN** the local base holds a commit no `landed` event names
- **THEN** the prepush refuses "the base is not the mirror's" as before
