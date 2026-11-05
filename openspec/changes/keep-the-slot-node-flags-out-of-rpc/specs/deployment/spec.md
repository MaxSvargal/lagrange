## MODIFIED Requirements

### Requirement: `deployment/FR-086` — each release slot's environment is rendered from one slot table
Each release slot's environment file and node flags file SHALL be rendered by the host roles from their templates and one slot table in the inventory, which names each slot's port base and distribution port; a slot's peer node SHALL be derived from the table, and no slot environment or node flags file SHALL be kept in the repository. The node flags, the slot's distribution port and the peer nodes it waits for at boot, SHALL reach only the commands that start the slot node, never a release client command (`rpc`, `remote`, `stop`) run with the slot's environment. The test that boots two peers with the slots' node flags SHALL read the rendered files.

#### Scenario: a slot's ports come from its table row {#deployment/FR-086/S1}
- **WHEN** a slot's port base changes in the slot table and the templates are rendered
- **THEN** that slot's files carry the new ports, the other slot's node flags name it as its peer node, and no other file changes

#### Scenario: a flag erl cannot parse fails the slot nodes test {#deployment/FR-086/S2}
- **WHEN** the node flags template quotes the peer node list with single quotes
- **THEN** the slot nodes test fails because a peer refuses to boot or the two do not connect

#### Scenario: a client command beside a slot takes neither its port nor its peer wait {#deployment/FR-086/S3}
- **WHEN** an operator runs the release's `rpc` with the slot's environment while the slot node runs and its peer slot is down
- **THEN** `rpc` answers from the slot node in well under the slot's 2 s peer wait
- **AND** the slot node holds the distribution port from its table row and waited for its peer at boot
