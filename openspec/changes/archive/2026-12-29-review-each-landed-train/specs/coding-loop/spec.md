## ADDED Requirements

### Requirement: `coding-loop/FR-12247` - every landing on main is reviewed once, after it lands

The watch SHALL keep the last reviewed commit of a repository's main and, when main moved past it, SHALL start one read-only review of the landings between them on the reviewer entry of the critical blast radius, whoever landed them. No landing SHALL wait on it. A landing whose own batch review gave a verdict (`coding-loop/FR-10456`) SHALL be left out, and landings during a review SHALL form the next range. The review SHALL start only with room on the host and at most once in 24 hours, a range with nothing to review not counted. Generated files the repository declares and resource snapshots SHALL stay out of its prompt, and a range too large for one session SHALL be split by top library directory. Each blocking finding on money, stock, access or tenant isolation SHALL start a fix run of blast radius critical, or, when none starts, open an inbox item; every other blocking finding SHALL open an inbox item. One `train_reviewed` event SHALL hold the range, the model, the tokens, each finding with its place and what became of it, and what was not read.

#### Scenario: landings by hand get one review and each blocking finding an owner {#coding-loop/FR-12247/S1}
- **GIVEN** two commits pushed to main by hand since the last reviewed commit
- **WHEN** the watch ticks and the review reports a blocking money finding, another blocking finding and a note
- **THEN** one session read both landings, the money finding is a task of one fix run of blast radius critical, the other is one inbox item, the event names what became of all three, and the next tick starts nothing

#### Scenario: a landing its batch review covers is not read again {#coding-loop/FR-12247/S2}
- **GIVEN** a batch a running loop landed, then a landing by hand
- **WHEN** the watch ticks before and after the batch's own review
- **THEN** the first tick starts nothing, and the second starts a review of the landing by hand alone

#### Scenario: a large range is split and generated files stay out {#coding-loop/FR-12247/S3}
- **GIVEN** a landing that changes three library directories, too large for one session, and a file a `generated:` row names
- **WHEN** the review runs
- **THEN** each directory is in one session's prompt, the generated file is in none, and the event names the file whose diff was cut

#### Scenario: a review waits for room {#coding-loop/FR-12247/S4}
- **GIVEN** main moved and the host has no room for a session
- **WHEN** the watch ticks, then ticks again with room
- **THEN** the first tick starts no review and the second starts one over the same range

#### Scenario: the landings of a day get one review {#coding-loop/FR-12247/S5}
- **GIVEN** a review that ended and a later landing by hand
- **WHEN** the watch ticks within 24 hours of that review, then ticks again after them
- **THEN** the first tick starts no review, and the second starts one over every landing since the last reviewed commit
