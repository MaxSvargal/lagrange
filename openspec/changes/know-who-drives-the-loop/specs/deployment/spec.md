## ADDED Requirements

### Requirement: `deployment/FR-244` - the host's converge writes each tenant's loop access from the host repo

For each tenant row with a `loop:` block, the host's converge SHALL write
the loop wrapper, the tenant's enter script, a sudoers drop-in with one
line per listed person that fixes the tenant and that person's own
account as the names passed, and the tenant's persons file, all owned by
root, and SHALL check the drop-in with `visudo -cf` before installing it.
It SHALL write nothing under a person's home directory. It SHALL refuse,
before any change, a block that names an account absent on the machine
or that marks no approver, naming the account or the tenant, and a
block in which two rows share an email, compared ignoring case, naming
both accounts and the email. A person
removed from the block SHALL lose their sudoers line at the next
converge.

The key options of every key line of a listed person SHALL be
`restrict,command="/usr/local/bin/lagrange-loop"`, unless the person's
rights row grants `shell: true`, when they SHALL be `restrict,pty` with
no command. The converge SHALL refuse, before any change, an account
whose rights rows in different tenants disagree on `shell`, naming the
account. Run as the forced command, the wrapper SHALL read the request
from `SSH_ORIGINAL_COMMAND`, split it into words by POSIX shell quoting
without running a shell, and SHALL refuse with its usage, starting
nothing, a request that is empty or does not begin with `lagrange-loop`
and a tenant name.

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

#### Scenario: the key reaches only the wrapper {#deployment/FR-244/S5}
- **GIVEN** the tenant of S1 converged and `alice`'s key installed with the key options this requirement gives
- **WHEN** `alice` runs `ssh alice@server lagrange-loop shop status`, then `ssh alice@server` with no command, then `ssh alice@server sh`, then `ssh alice@server 'lagrange-loop shop status; sh'`
- **THEN** the first prints `shop`'s status, the second and third get the wrapper's usage and start nothing, and the fourth passes `status;` and `sh` to the loop as words, which refuses them, and no shell starts

#### Scenario: a shell is an explicit grant {#deployment/FR-244/S6}
- **GIVEN** `bob` listed in tenants `shop` and `blog`, with `shell: true` on his `shop` row only
- **WHEN** the host's converge runs, and runs again with `shell: true` on both rows
- **THEN** the first run refuses naming `bob` before any change, and the second gives `bob`'s key lines the options `restrict,pty` with no command while `alice`'s keep the forced command

#### Scenario: two rows share an email {#deployment/FR-244/S7}
- **GIVEN** tenant `shop`'s block of S1 converged, then `bob`'s row given the email `Alice@x` while `alice`'s row holds `alice@x`
- **WHEN** the host's converge runs
- **THEN** it refuses naming `alice`, `bob` and the email before any change, and `shop`'s persons file still holds `bob`'s previous email
