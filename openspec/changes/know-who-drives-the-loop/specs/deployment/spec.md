## ADDED Requirements

### Requirement: `deployment/FR-244` - the host's converge writes each tenant's loop access from the host repo

For each tenant row with a `loop:` block, the host's converge SHALL write
the loop wrapper, the tenant's enter script, a sudoers drop-in with one
line per listed person that fixes the tenant and that person's own
account as the names passed, and the tenant's persons file, all owned by
root, and SHALL check the drop-in with `visudo -cf` before installing it.
It SHALL write nothing under a person's home directory. It SHALL refuse,
before any change, a block that names an account absent on the machine
or that marks no approver, naming the account or the tenant. A person
removed from the block SHALL lose their sudoers line at the next
converge.

#### Scenario: two persons {#deployment/FR-244/S1}
- **GIVEN** tenant `shop` with a `loop:` block listing `alice` as approver and `bob`, both existing accounts
- **WHEN** the host's converge renders it
- **THEN** the drop-in holds two lines, each passing `shop` and that person's own account, `visudo -cf` accepts it, the persons file lists both with their marks, and no file under either home directory changed

#### Scenario: an account that does not exist {#deployment/FR-244/S2}
- **GIVEN** a `loop:` block listing `carol`, who has no account on the machine
- **WHEN** the host's converge runs
- **THEN** it refuses naming `carol` before any change

#### Scenario: a person removed {#deployment/FR-244/S3}
- **GIVEN** the tenant of S1 converged, and `bob` then removed from its block
- **WHEN** the host's converge runs again
- **THEN** the drop-in holds only `alice`'s line, and `bob`'s `lagrange-loop shop status` is refused by name

#### Scenario: no approver {#deployment/FR-244/S4}
- **GIVEN** a `loop:` block whose persons are all drivers
- **WHEN** the host's converge runs
- **THEN** it refuses naming the tenant before any change
