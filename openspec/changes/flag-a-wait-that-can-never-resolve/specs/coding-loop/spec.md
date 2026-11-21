## ADDED Requirements

### Requirement: `coding-loop/FR-572` - the watch raises a wait that can never resolve

At its start, every `health: [never_hours:]` hours (default 6) and after
each move of the base, the watch SHALL classify the blockers of each
waiting change by the rule of `verification/FR-1362` and by a `depends_on`
name that matches no change. For each permanent blocker it SHALL keep one
orchestrator item per change and kind, naming the edge, the reason and a
recommended answer (drop the edge, restore the dependency, or remove the
newest edge of the cycle), and the change's wait line SHALL read
`can never resolve: REASON`. The item SHALL close at the first recheck that
no longer finds the blocker. `mix lagrange.loop metrics` SHALL show the
count of changes in such a wait.

#### Scenario: a dependency withdrawn after approval {#coding-loop/FR-572/S1}
- **GIVEN** approved change `a` waiting on approved change `b`, and a base move that sets `b`'s status to `withdrawn`
- **WHEN** the watch ticks after the move, and again
- **THEN** one orchestrator item names `a -> b`, `withdrawn` and the answer to drop the edge, the second tick adds none, and `a`'s wait line starts `can never resolve:`

#### Scenario: the item closes when the edge is dropped {#coding-loop/FR-572/S2}
- **GIVEN** the item of `coding-loop/FR-572/S1`, and `a`'s `depends_on` then edited to drop `b`
- **WHEN** the watch's next recheck runs
- **THEN** the item is closed and `a` is no longer waiting on `b`
