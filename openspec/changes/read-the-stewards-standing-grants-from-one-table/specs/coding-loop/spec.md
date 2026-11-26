## ADDED Requirements

### Requirement: `coding-loop/FR-904` - one grants table names each standing grant and who may use it

The steward policy SHALL accept a `grants:` key: a list of grants, each with `id`, `to` (`steward` or `orchestrator`), `words`, `given` (a date), `kinds` (act kinds from the fixed vocabulary), `repos` and an optional `ends` (a date). Every `allow:` entry SHALL name a `grant:`. An entry whose grant is missing, has ended, is given `to: orchestrator`, does not list the entry's action kind or does not list the entry's repository SHALL be refused when the policy reads, named once with its cause in the steward's digest, while the other entries still read. Every audit row the steward writes SHALL carry the id of the grant it acted under. `mix lagrange.loop steward --grants` SHALL print each grant with the count of steward acts under it over the last 7 days.

#### Scenario: an entry resting on a grant that lacks its kind is refused alone {#coding-loop/FR-904/S1}
- **GIVEN** a policy with grant `13` `to: steward` of kinds `[rerun]`, an entry `rerun-a` on grant `13` and an entry `land-a` of action `land` on grant `13`
- **WHEN** the policy reads
- **THEN** `rerun-a` is allowed, `land-a` is refused naming grant `13` and kind `land`, and the digest holds one item naming `land-a`

#### Scenario: an ended grant stops its entries on the day after its end {#coding-loop/FR-904/S2}
- **GIVEN** grant `17` with `ends: 2026-11-30` and an entry on it, and a clock at 2026-12-01
- **WHEN** a pass runs on a matching row
- **THEN** the entry takes no action and the digest names grant `17` as ended

#### Scenario: an audit row names its grant {#coding-loop/FR-904/S3}
- **GIVEN** an allowed `rerun` entry on grant `13` and a matching stream row
- **WHEN** the pass acts
- **THEN** both audit rows of the act carry `grant: 13`, and `steward --grants` prints grant `13` with one act

### Requirement: `coding-loop/FR-905` - a fixed not-granted list that no grant to the steward can widen

The steward SHALL hold, in code and not in the policy, the not-granted kinds: approving a change other than by the fixed rule of `coding-loop/FR-593`, a person step (accepting or rejecting a change request, a commit with `Approved-By: person`), a push to a remote other than the loop's own mirrors, any act on a production row, and the kinds the deny list of `coding-loop/FR-368` refuses. A grant `to: steward` that lists a not-granted kind SHALL NOT read, and its entries SHALL be refused as in `coding-loop/FR-904`. A grant `to: orchestrator` MAY list `person_clear`; the steward SHALL only route items of that kind to the orchestrator session and SHALL NOT act on them.

#### Scenario: a grant to the steward listing a person step does not read {#coding-loop/FR-905/S1}
- **GIVEN** grant `13` `to: steward` with kinds `[rerun, person_clear]` and an entry on it
- **WHEN** the policy reads
- **THEN** grant `13` is refused naming `person_clear` as not granted, and the entry is refused naming the grant

#### Scenario: a grant to the orchestrator may list person steps but the steward never acts on them {#coding-loop/FR-905/S2}
- **GIVEN** grant `13` `to: orchestrator` with kinds `[person_clear]` and a pending person item
- **WHEN** a pass runs
- **THEN** the pass runs no command for the item, and the item is addressed to the orchestrator naming grant `13`
