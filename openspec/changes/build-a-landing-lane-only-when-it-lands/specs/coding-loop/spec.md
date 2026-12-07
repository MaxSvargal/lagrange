## ADDED Requirements

### Requirement: `coding-loop/FR-2071` - a landing lane holds a build only while it lands

A run's hand-off to the land queue (`coding-loop/FR-155`) SHALL check out its lane with no `deps/` and no `_build`. The lander SHALL, before a lane's gates, copy the repository checkout's `deps/` and `_build` into a lane that has no `deps/`.

#### Scenario: a queued hand-off lane holds no build {#coding-loop/FR-2071/S1}
- **GIVEN** a run whose slot holds `deps/` and `_build`
- **WHEN** it hands its change off to the land queue
- **THEN** the queued lane has neither `deps/` nor `_build`

#### Scenario: the lander gives a lane with no build the checkout's build before its gates {#coding-loop/FR-2071/S2}
- **GIVEN** a queued lane with no `deps/` and a repository checkout that holds `deps/` and `_build`
- **WHEN** the lander lands the lane
- **THEN** its gate steps run in a lane that holds the checkout's `deps/` and `_build`
