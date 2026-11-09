## ADDED Requirements

### Requirement: `coding-loop/FR-175` - the loop's person items reach the owners of the change

A person item (`coding-loop/FR-054`) about a change SHALL carry
`capability_owners`, the owners (`verification/FR-1136`) of the
capabilities the change touches in the order the owners setting lists
them, or none when no touched capability has owners. An owner is named
by email. When the host profile names a persons file
(`coding-loop/FR-180`), the loop SHALL join each owner's email, ignoring
case, to the rights row whose `email` matches (`deployment/FR-244`) to
find the owner's account; an email with no such row SHALL be named by
`status` as an unmatched owner of its capability and SHALL be left out
of the addressees, and the item SHALL still go to the other addressees.
With no persons file, an owner's email is its account. The `on_wait`
input (`coding-loop/FR-010`) SHALL carry `owner` (`coding-loop/FR-183`),
`capability_owners`, each with its `email` and its `account` or none,
and `addressees`: the change owners' accounts first, then the capability
owners' accounts, each account once, so a change owner who also owns a
touched capability gets one notice. `inbox --for person NAME` and its
MCP tool SHALL list the items whose `capability_owners` name NAME, by
email or by joined account, and the items with no `capability_owners`,
and `inbox --for person` with no name SHALL list all of them as today.
`mix gatehouse.openspec.person --person NAME` SHALL list the person
queue's items for changes touching a capability NAME owns and the items
for changes touching no owned capability. An answer to an item from a
person not among its addressees SHALL be accepted and recorded with who
answered, so an absent owner never stalls the loop.

#### Scenario: a question about a billing change {#coding-loop/FR-175/S1}
- **GIVEN** `owners: %{"billing" => ["ana@x"]}`, rights rows for `ana` (`ana@x`), `ivan` (`ivan@x`) and `dan`, and a running change owned by `dan` touching `billing` whose coder asks a person-addressed question
- **WHEN** `ana` and `ivan` each run `inbox --for person` with their accounts
- **THEN** `ana` sees the item, `ivan` does not, and `on_wait` received `capability_owners: [%{email: "ana@x", account: "ana"}]` and `addressees: ["dan", "ana"]`

#### Scenario: no owners, everyone sees it {#coding-loop/FR-175/S2}
- **GIVEN** a person item about a change touching only unowned capabilities
- **WHEN** `ivan` runs `inbox --for person ivan`
- **THEN** the item is listed

#### Scenario: another person answers {#coding-loop/FR-175/S3}
- **GIVEN** the item of S1
- **WHEN** `ivan` answers it
- **THEN** the loop takes the answer and the run event names `ivan` as who answered

#### Scenario: the change owner also owns the capability {#coding-loop/FR-175/S4}
- **GIVEN** `owners: %{"billing" => ["ana@x", "ivan@x"]}`, the rights rows of S1, `on_wait` set to a command that keeps its input, and a change holding `owner: ana` that touches `billing`
- **WHEN** an item for the person opens on it
- **THEN** `on_wait` ran once for the item, its `owner` names `ana`, its `capability_owners` name `ana@x` and `ivan@x`, and its `addressees` are `["ana", "ivan"]`, with `ana` once

#### Scenario: an owner with no rights row on this host {#coding-loop/FR-175/S5}
- **GIVEN** `owners: %{"billing" => ["ana@x", "olga@x"]}`, the rights rows of S1 and none with `olga@x`, and a change owned by `dan` touching `billing`
- **WHEN** an item for the person opens on it, and a person runs `status`
- **THEN** `on_wait` received `olga@x` in `capability_owners` with no account and `addressees: ["dan", "ana"]`, and `status` names `olga@x` as an unmatched owner of `billing`
