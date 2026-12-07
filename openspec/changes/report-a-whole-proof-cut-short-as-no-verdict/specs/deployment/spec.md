## ADDED Requirements

### Requirement: `deployment/FR-2217` - a whole proof cut short is no verdict on main

When the prepush `lagrange-green` waits on ends with exit 124, at a deadline
or stopped as hung, `lagrange-green` SHALL print a line naming the short sha
and `deadline, not a verdict`, SHALL write neither `lagrange-green-failed`
nor `lagrange-green-full`, SHALL leave `green`, and SHALL exit 75, so the
next run proves the same tip. Every other non-zero exit SHALL still mark main
red as `deployment/FR-258` and `deployment/FR-295` say.

#### Scenario: a proof that ends with 124 marks nothing red and is proved again {#deployment/FR-2217/S1}
- **GIVEN** a mirror whose `main` has no `green`, and a prepush whose wait ends with 124
- **WHEN** `lagrange-green` runs, then runs again with a prepush that passes
- **THEN** the first run prints `deadline, not a verdict`, exits 75 and leaves no `lagrange-green-failed`, no `lagrange-green-full` and no lock; the second starts the proof of the same tip again, writes `passed` and moves `green`; a prepush that ends 1 still writes both files
