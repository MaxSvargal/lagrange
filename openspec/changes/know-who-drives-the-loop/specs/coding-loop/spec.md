## ADDED Requirements

### Requirement: `coding-loop/FR-180` - a person is the Unix account the SSH login authenticated

When the host profile names a persons file, every `mix lagrange.loop`
command SHALL take its person from the account the host's wrapper
passes, and SHALL ignore any person the caller's environment or
arguments name. A command that decides (`coding-loop/FR-9`) SHALL be
refused, naming the wrapper, when no person was passed. When the profile
names no persons file, the person SHALL be `LAGRANGE_PERSON` when the
actor is a person (`verification/FR-1312`), else the Unix account that
runs the command, and no command SHALL be refused for who runs it.

#### Scenario: the login names the person {#coding-loop/FR-180/S1}
- **GIVEN** a persons file for tenant `shop` that lists `alice`, and a chat whose MCP entry is `ssh alice@host lagrange-loop shop`
- **WHEN** the chat calls `pause` for loop L
- **THEN** `log` names the pause's person `alice`

#### Scenario: a person named by the caller is ignored {#coding-loop/FR-180/S2}
- **GIVEN** the persons file of S1, which also lists `bob`
- **WHEN** `alice` runs `LAGRANGE_LOOP_PERSON=bob lagrange-loop shop pause L`
- **THEN** `log` names the pause's person `alice`, and no event names `bob`

#### Scenario: a deciding command without the wrapper {#coding-loop/FR-180/S3}
- **GIVEN** the persons file of S1
- **WHEN** the service account runs `mix lagrange.loop pause L` with no person passed
- **THEN** it is refused naming the wrapper, and L is not paused

#### Scenario: a developer's machine {#coding-loop/FR-180/S4}
- **GIVEN** a host profile with no `persons` key, and the Unix account `max`
- **WHEN** `max` runs `mix lagrange.loop pause L`
- **THEN** L is paused and `log` names the person `max`

#### Scenario: an agent names a person {#coding-loop/FR-180/S5}
- **GIVEN** a host profile with no `persons` key, the Unix account `max`, and a main session bound as `orchestrator`
- **WHEN** the session runs `LAGRANGE_PERSON=alice mix lagrange.loop pause L`
- **THEN** it is refused naming `LAGRANGE_PERSON` and the actor, and L is not paused

### Requirement: `coding-loop/FR-181` - every act names its person and its actor

Each run event of a command SHALL name its person (`coding-loop/FR-180`),
its actor (`person` or `orchestrator`, `coding-loop/FR-9`) and its
source (`coding-loop/FR-14`), and `log --person NAME` SHALL list only
that person's acts. An approval the loop makes for a person SHALL name
that person in its `Person:` trailer and as the commit's author, from
the persons file, and SHALL NOT take either from the git configuration
of the account the loop runs as.

#### Scenario: two people, one loop {#coding-loop/FR-181/S1}
- **GIVEN** a loop of tenant `shop` and a persons file listing `alice` and `bob`
- **WHEN** `alice`'s chat answers an orchestrator's item with `--by orchestrator`, and `bob` pauses the loop from a terminal through the wrapper
- **THEN** `log` shows the answer with `alice`, `orchestrator` and `mcp`, the pause with `bob`, `person` and `cli`, and `log --person bob` lists only the pause

#### Scenario: an approval through the loop {#coding-loop/FR-181/S2}
- **GIVEN** `alice` marked approver, and the service account's git configuration naming another user
- **WHEN** `alice`'s chat approves change C through the loop's approve tool
- **THEN** the approval commit's `Person:` trailer names `alice`, and its author is the name and email the persons file gives for `alice`

### Requirement: `coding-loop/FR-182` - only listed persons drive a tenant's loop, and only approvers decide as a person

The persons file SHALL list, for one tenant, each person who may drive
its loop and whether they may approve as a person. The wrapper and the
loop SHALL each refuse a person the file does not list, naming the
person, the tenant and the file. A listed person not marked approver
SHALL be refused, naming the tenant's approvers, for an approval as a
person and for every escalation item of `coding-loop/FR-54` decided
without `--by orchestrator`, and SHALL keep every act an orchestrator may
take.

#### Scenario: a person the file does not list {#coding-loop/FR-182/S1}
- **GIVEN** a persons file for `shop` that does not list `carol`
- **WHEN** `carol`'s chat starts `ssh carol@host lagrange-loop shop`
- **THEN** it is refused naming `carol`, `shop` and the file, and `status` shows no orchestrator present

#### Scenario: another tenant's person {#coding-loop/FR-182/S2}
- **GIVEN** `alice` listed for `shop` and not for `blog`
- **WHEN** `alice` runs `lagrange-loop blog status`
- **THEN** it is refused naming `alice`, `blog` and `blog`'s persons file

#### Scenario: a driver who is no approver {#coding-loop/FR-182/S3}
- **GIVEN** `bob` listed for `shop` and not marked approver, and a `critical` change waiting for a person's `accept`
- **WHEN** `bob` calls `accept` for it without `--by orchestrator`, and then `pause` for its loop
- **THEN** the accept is refused naming `shop`'s approvers and the change still waits, and the pause holds the loop with `bob` as its setter

#### Scenario: an approver decides {#coding-loop/FR-182/S4}
- **GIVEN** `alice` marked approver and the change of S3
- **WHEN** `alice` calls `accept` for it
- **THEN** the change lands, and `log` names the accept's person `alice` and actor `person`

### Requirement: `coding-loop/FR-183` - a person's item names the person who owns the change

An item addressed to the person (`coding-loop/FR-54`) SHALL name the
change's owner: the account in the change's metadata key `owner:`, else
the account in the `Person:` trailer of the commit that last approved
the change when the persons file lists it, else every approver in the
persons file. The `on_wait` input (`coding-loop/FR-10`) SHALL carry
`owner`, a list of each owner's `account`, `name` and `email` and the
`source` that named them (`metadata`, `approver` or `approvers`), and
`addressees`, the accounts to notify: the owners' accounts first, then
the accounts of the capability owners `coding-loop/FR-175` adds as
`capability_owners`, each account once. A capability owner is named by
email in the product's repository and joined to an account through the
rights row's `email` (`deployment/FR-244`), as `coding-loop/FR-175`
states. With no capability owners, `addressees` SHALL be the owners'
accounts. `inbox --mine` SHALL list only the items, for either addressee, of
changes whose owner is the connected person.

#### Scenario: the approver owns the change {#coding-loop/FR-183/S1}
- **GIVEN** `on_wait` set to a command that keeps its input, and change C approved through the loop by `alice`
- **WHEN** C's coder files a change request naming a requirement archived under `openspec/specs/`
- **THEN** the input's `owner` names `alice` with her name and email and the source `approver`, and its `addressees` are `["alice"]`

#### Scenario: the metadata names the owner {#coding-loop/FR-183/S2}
- **GIVEN** change C approved by `alice` and holding `owner: bob` in its metadata
- **WHEN** an item for the person opens on C
- **THEN** the `on_wait` input names `bob` with the source `metadata`

#### Scenario: no listed owner {#coding-loop/FR-183/S3}
- **GIVEN** a change with no `owner:` key whose approval trailer names an account the persons file does not list, and approvers `alice` and `dan`
- **WHEN** an item for the person opens on it
- **THEN** the `on_wait` input names `alice` and `dan` with the source `approvers`

#### Scenario: my changes first {#coding-loop/FR-183/S4}
- **GIVEN** an orchestrator's item on change C owned by `alice` and one on change D owned by `bob`
- **WHEN** `alice`'s chat calls `inbox --mine`
- **THEN** it lists C's item and not D's
