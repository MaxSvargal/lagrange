## MODIFIED Requirements

### Requirement: `coding-loop/FR-665` - a failed change is tried again a bounded number of times

When the newest code loop of an approved change ended `failed`, and was neither refused, orphaned, stopped nor a platform crash, the watch SHALL read the loop's class as `coding-loop/FR-570` does and SHALL start the change again, from that loop's branch when it exists, at most `failed_retries:` (default 2) times in a row per class. A `transient` loop SHALL start again after the backoff of `coding-loop/FR-570`. A `merits` loop SHALL start again once the base moved past the loop's commit or `failed_retry_hours:` (default 6) passed since the loop ended, whichever comes first, and SHALL keep the orchestrator item of `coding-loop/FR-570` open while it waits. Past its retries a `transient` change SHALL keep that orchestrator item, and a `merits` change SHALL keep a wait line and one person item `failed:CHANGE:LOOP` naming the failure and how to run it by hand; either SHALL start again once the base moves past the newest loop's commit (`coding-loop/FR-570`). Until a retry is due the change's wait line SHALL name when it retries.

#### Scenario: a moved base starts the failed change again {#coding-loop/FR-665/S1}
- **GIVEN** an approved change whose only loop failed on its merits, and main moved past that loop's commit
- **WHEN** the watch ticks
- **THEN** it starts the change again from the failed loop's branch

#### Scenario: the hours start it again on an unmoved base {#coding-loop/FR-665/S2}
- **GIVEN** the failed change of S1 on an unmoved base
- **WHEN** the watch ticks one hour after the failure, then seven hours after it
- **THEN** the first tick starts nothing and its wait line names when the change retries, and the second starts it

#### Scenario: retries used up ask a person once {#coding-loop/FR-665/S3}
- **GIVEN** an approved change whose two newest loops failed on their merits, with `failed_retries: 1`
- **WHEN** the watch ticks twice on the newest loop's commit, then once after main moved past it
- **THEN** the first two ticks start nothing and one `failed:` person item names the newest loop, and the third starts the change from that loop's branch
