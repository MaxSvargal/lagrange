## ADDED Requirements

### Requirement: `coding-loop/FR-028` — the loop approves by a standing rule and checks the result before the merge

When a draft on the base has no blocking spec review finding and a rule
covers it (`verification/FR-1013`), the watch SHALL, for a rule in mode
`on` and under its `per_day`, approve it with `--by-rule`, and for a rule
in mode `shadow`, write "would approve under the rule" in the digest and
record the person's later approve or close as agreement or disagreement.
Before taking the merge lock, the finish of a change approved by a rule
SHALL run `--check-rule` (`verification/FR-1014`); a failure, or any
reviewer finding, SHALL park the change with an ask for a person's
approval and leave the base unchanged.

#### Scenario: a rule on {#coding-loop/FR-028/S1}
- **GIVEN** a rule in mode `on` covering a steward draft with no review findings
- **WHEN** the watch reads the base
- **THEN** the draft is approved by the rule, and the next watch starts its loop

#### Scenario: a rule in shadow {#coding-loop/FR-028/S2}
- **GIVEN** a rule in mode `shadow` covering a draft
- **WHEN** the watch reads the base and a person then approves the draft
- **THEN** the draft was not approved by the rule, the digest said it would be, and the rule's record gains one agreement

#### Scenario: a diff outside the rule {#coding-loop/FR-028/S3}
- **GIVEN** a change approved by a rule for `test/**` whose coder also edited a file under `lib/`
- **WHEN** the finish runs
- **THEN** the change parks with an ask naming the file, and the base is unchanged

### Requirement: `coding-loop/FR-029` — numbers pause a rule, and only a person resumes it

The loop SHALL pause a rule, naming the signal, when: the base gate
fails on a merge the rule approved; a person reverts a change the rule
approved; a person closes a draft the rule in shadow would approve; one
file was changed by more than `churn` (default 3) changes the rule
approved within 7 days; or changes the rule approved that no person
marked seen exceed `unseen_max` (default 20). A paused rule SHALL approve
nothing. `mix lagrange.loop rules` SHALL print each rule's mode, pause and
signal, agreements and disagreements in shadow, approvals, merges and
reverts, and SHALL suggest `on` for a shadow rule past `promote_after`
(default 20) agreements and no disagreement. `rules resume NAME` SHALL
refuse an agent actor. `mix lagrange.loop seen` SHALL mark the approved
changes in the last digest as seen by the person.

#### Scenario: a red base {#coding-loop/FR-029/S1}
- **GIVEN** a merge approved by rule `deps` after which the base gate fails
- **WHEN** the watch reads the base
- **THEN** `deps` is paused naming the commit, and no further draft is approved by it until a person resumes it

#### Scenario: nobody watching {#coding-loop/FR-029/S2}
- **GIVEN** `unseen_max: 2` and two approved changes no person marked seen
- **WHEN** a third draft is covered by the rule
- **THEN** the rule is paused naming the signal, and after `seen` and `rules resume` it approves again

#### Scenario: an agent resumes {#coding-loop/FR-029/S3}
- **WHEN** `rules resume deps` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it refuses and the rule stays paused
