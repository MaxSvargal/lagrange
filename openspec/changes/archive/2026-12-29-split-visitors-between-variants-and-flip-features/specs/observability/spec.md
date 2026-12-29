## ADDED Requirements

### Requirement: `observability/FR-047` — enrolment and each goal are counted once per browser, per experiment and variant

The platform SHALL count a browser's enrolment in an experiment once, when
its assignment is first stored, and each declared goal once per browser
and experiment, when the product reports it, under the browser's variant.
A forced variant, a crawler and a goal the experiment does not declare
SHALL count nothing. The counts SHALL be tagged with the experiment's key
and the variant (and the goal), never the visitor id, and SHALL be
readable per minute through the platform's metric series.

#### Scenario: a browser counts once however often it returns {#observability/FR-047/S1}
- **WHEN** a browser is enrolled in `b`, reloads the page five times, and reports the goal `brief` three times
- **THEN** the series for that experiment show one enrolment and one `brief` under `b`, and no tag holds the visitor id

#### Scenario: forced, crawler and undeclared goals count nothing {#observability/FR-047/S2}
- **WHEN** a browser forced by the query reports a declared goal, a crawler opens the page, and an enrolled browser reports an undeclared goal
- **THEN** no enrolment or goal is counted for any of them
