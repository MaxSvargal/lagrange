## ADDED Requirements

### Requirement: `coding-loop/FR-665` - a failed change is tried again a bounded number of times

When the newest code loop of an approved change ended `failed`, and was neither refused, orphaned, stopped nor a platform crash, the watch SHALL start the change again, from that loop's branch when it exists, once the base moved past the loop's commit or `failed_retry_hours:` (default 6) passed since the loop ended, whichever comes first. It SHALL do so at most `failed_retries:` (default 1) times in a row; after that the change SHALL keep a wait line and one person item `failed:CHANGE:LOOP` naming the failure and how to run it by hand. Until a retry is due the change's wait line SHALL name when it retries.

#### Scenario: a moved base starts the failed change again {#coding-loop/FR-665/S1}
- **GIVEN** an approved change whose only loop failed, and main moved past that loop's commit
- **WHEN** the watch ticks
- **THEN** it starts the change again from the failed loop's branch

#### Scenario: the hours start it again on an unmoved base {#coding-loop/FR-665/S2}
- **GIVEN** the failed change of S1 on an unmoved base
- **WHEN** the watch ticks one hour after the failure, then seven hours after it
- **THEN** the first tick starts nothing and its wait line names when the change retries, and the second starts it

#### Scenario: retries used up ask a person once {#coding-loop/FR-665/S3}
- **GIVEN** an approved change whose two newest loops failed, with `failed_retries: 1`
- **WHEN** the watch ticks twice with main moved
- **THEN** it starts nothing and one `failed:` person item names the newest loop

### Requirement: `coding-loop/FR-666` - each contract is parsed once, and kept while unchanged

One read of the watch or the status SHALL parse the YAML of each distinct `contract.yaml` text at most once, whatever number of dependency edges point at its change. A parsed contract SHALL be kept per account on disk, keyed by its text, so a later process does not parse an unchanged text again; a kept entry that does not read back SHALL be parsed again, and `GATEHOUSE_YAML_CACHE=off` SHALL turn the disk copy off.

#### Scenario: one parse per contract {#coding-loop/FR-666/S1}
- **GIVEN** four approved changes, three of them depending on the first
- **WHEN** the watch reads them
- **THEN** the YAML parser runs at most four times on their contracts

#### Scenario: the next process parses only what changed {#coding-loop/FR-666/S2}
- **GIVEN** the changes of S1 read once
- **WHEN** a second process reads them, and a third after one contract changed
- **THEN** the second parses none, the third one; with the kept entries corrupted a read parses all four
