## ADDED Requirements

### Requirement: `coding-loop/FR-1984` - a wait holds only the tasks that need it

When a task stops blocked on another task, the runner SHALL hold a later
task of the same change only when that later task names the waited task
(in a `{depends ...}` marker or its text) or names the blocked task, or
belongs to the blocked task's numbered group after it. Every other later
task SHALL be picked in its usual order.

#### Scenario: an independent task runs {#coding-loop/FR-1984/S1}
- **GIVEN** tasks 2.1 (person), 2.2 blocked waiting on 2.1, 2.3, and 3.1 that names neither
- **WHEN** 2.2 stops blocked
- **THEN** 2.3 is held and 3.1 starts
