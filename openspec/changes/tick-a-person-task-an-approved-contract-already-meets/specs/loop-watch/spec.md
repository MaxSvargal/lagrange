## ADDED Requirements

### Requirement: `coding-loop/FR-597` - the runner ticks a met person task instead of skipping it

Before it records the skips of `coding-loop/FR-235`, the runner SHALL
apply the rule of `verification/FR-1368` in its worktree to each
attended task it picked, commit each met task there with the rule's
commit, and record a `ticked_by_rule` event naming the change, the task
and the commit in place of the `skipped` event. A met task SHALL NOT be
skipped, SHALL NOT hold its change `waiting`, and SHALL reach the base
only with the lane's landing. A change whose open tasks were all met
person tasks SHALL be finished and landed as a change whose tasks are
done. An attended task the rule does not meet SHALL be skipped as before.

#### Scenario: a met person task does not hold the change {#coding-loop/FR-597/S1}
- **GIVEN** an `approved` change whose open tasks are 2.1, a plain task, and 3.1, the met approval task of `verification/FR-1368/S1`
- **WHEN** the loop runs the change
- **THEN** the lane holds a commit ticking 3.1 with `Tick-Rule: verification/FR-1368`, a `ticked_by_rule` event names 3.1, no `skipped` event names it, 2.1 gets a run, and the change ends finished, not `waiting`

#### Scenario: an unmet person task is still skipped {#coding-loop/FR-597/S2}
- **GIVEN** the change of S1 whose task 3.1's person file reads `Command: mix host.converge --host loop`
- **WHEN** the loop runs the change
- **THEN** 3.1 stays open, a `skipped` event names it as attended, no commit carries `Tick-Rule:`, and the change ends `waiting`
