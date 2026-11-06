## MODIFIED Requirements

### Requirement: `coding-loop/FR-018` — an agent never approves, and the loop starts what was approved

The loop SHALL change a change's status to approved only by a standing
rule (`coding-loop/FR-028`). Its MCP server SHALL offer an `approve` tool
that runs `mix gatehouse.openspec.approve` with the names given and
`--commit`, as the person driving the chat. Every agent session the loop
starts SHALL run with `GATEHOUSE_ACTOR=agent` and without the loop's MCP
server, and every commit the loop makes itself SHALL be made with
`GATEHOUSE_ACTOR=runner`. The watch SHALL start an approved change on its
next read of the base after the approval reaches it, whoever approved it.

#### Scenario: approved from a chat {#coding-loop/FR-018/S1}
- **GIVEN** three planned drafts on the base with no open dependency among them
- **WHEN** a person's chat calls `approve` with the three
- **THEN** the base gains one approval commit, and the next watch starts the loops the locks and limits allow

#### Scenario: a planner tries to approve {#coding-loop/FR-018/S2}
- **WHEN** a scripted planner writes `status: approved` in its change's metadata
- **THEN** the plan's check fails naming the status line, and nothing reaches the base

## ADDED Requirements

### Requirement: `coding-loop/FR-028` — the loop approves by a standing rule and checks the result before the merge

When a rule covers a maintenance draft on the base
(`verification/FR-1108`), the watch SHALL, for a rule in mode `on` and
under its `per_day`, approve it with `--by-rule` as `runner`, and for a
rule in mode `shadow`, record "would approve under the rule" and the
person's later approve or close as agreement or disagreement. Before
taking the merge lock, the finish of a change a rule approved SHALL run
`mix gatehouse.openspec.rule check` (`verification/FR-1109`) in place of
any spec review; a failure, or any reviewer finding, SHALL park the
change with an ask for a person's approval and leave the base unchanged.

#### Scenario: a rule on {#coding-loop/FR-028/S1}
- **GIVEN** a rule in mode `on` covering a steward's maintenance draft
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

The loop SHALL hold a rule (`coding-loop/FR-011`), naming the signal,
until a person's `resume --rule NAME`, when: the base check
(`coding-loop/FR-021`) fails on a head a merge the rule approved
produced; a change the rule approved is reverted, by a person or by the
loop; a person closes a draft the rule in shadow would approve; one file
was changed by more than `churn` (default 3) changes the rule approved
within 7 days; or rule approvals and shadow verdicts no person has seen
exceed `unseen_max` (default 20). A held rule SHALL approve nothing.
Each rule approval and shadow verdict SHALL be sent through `on_wait` when
it happens. `mix lagrange.loop rules` SHALL print each rule's mode, pause
and signal, agreements and disagreements in shadow, approvals, merges,
reverts and unseen items, and SHALL suggest `on` for a shadow rule past
`promote_after` (default 20) agreements and no disagreement.
`mix lagrange.loop seen`
SHALL mark every rule approval and shadow verdict up to the time it runs
as seen.

#### Scenario: a red base {#coding-loop/FR-029/S1}
- **GIVEN** a merge approved by rule `deps` after which the base check fails
- **WHEN** the watch reads the base
- **THEN** `deps` is held naming the commit, and no further draft is approved by it until a person resumes it

#### Scenario: nobody watching {#coding-loop/FR-029/S2}
- **GIVEN** `unseen_max: 2` and two rule approvals no person has seen
- **WHEN** a third draft is covered by the rule
- **THEN** the rule is held naming the signal, and after `seen` and `resume --rule` it approves again

#### Scenario: an agent resumes {#coding-loop/FR-029/S3}
- **WHEN** `resume --rule deps` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it refuses and the rule stays held

#### Scenario: a reverted change {#coding-loop/FR-029/S4}
- **WHEN** a person reverts on the base a change rule `deps` approved
- **THEN** `deps` is held naming the revert commit
