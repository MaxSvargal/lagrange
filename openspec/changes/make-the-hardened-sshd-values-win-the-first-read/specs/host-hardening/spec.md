## ADDED Requirements

### Requirement: `deployment/FR-572` - the hardened sshd values win wherever another file sets them

Before the `access` role copies its sshd drop-in it SHALL comment out, as
`# lagrange-superseded: <original line>`, every active line that sets a
keyword of `lagrange_sshd_effective` in `/etc/ssh/sshd_config` above its first
`Match` line and in each other `/etc/ssh/sshd_config.d/*.conf`, matching the
keyword in any letter case with a space or `=` before the value. A file it
changes SHALL keep a dated backup, SHALL be written only when `sshd -t` accepts
the result, and SHALL cause one reload for the whole converge. A line inside a
`Match` block and a keyword outside `lagrange_sshd_effective` SHALL stay as
they are. A second run SHALL change no file and make no backup. The `sshd -T`
read-back SHALL stay the proof that each hardened value holds.

#### Scenario: a line above the Include loses {#deployment/FR-572/S1}
- **GIVEN** an `sshd_config` that sets `PermitRootLogin prohibit-password` on line 3 before `Include sshd_config.d/*.conf` and `permitrootlogin yes` on line 45, and a drop-in `10-resher.conf` that sets `PermitRootLogin prohibit-password`
- **WHEN** the `sshd` tasks of the `access` role run with a replacement login present
- **THEN** each of the three lines reads `# lagrange-superseded: ` followed by the original line, each of the two files has a dated backup holding the original, and the drop-in holds `PermitRootLogin no`

#### Scenario: Match blocks and other keywords stay {#deployment/FR-572/S2}
- **GIVEN** an `sshd_config` whose `Match User backup` block sets `PasswordAuthentication yes` and which sets `UsePAM yes` above it
- **WHEN** the `sshd` tasks run
- **THEN** the `Match` block line and the `UsePAM` line are unchanged

#### Scenario: a second run changes nothing {#deployment/FR-572/S3}
- **GIVEN** the files of S1 after the tasks ran once
- **WHEN** the tasks run again
- **THEN** no file changes, no further backup exists, and no reload is notified

#### Scenario: a result sshd refuses is not written {#deployment/FR-572/S4}
- **GIVEN** an `sshd_config` that `sshd -t` refuses after the edit
- **WHEN** the tasks run
- **THEN** the file keeps its bytes, no backup of it exists, and the play fails

### Requirement: `deployment/FR-573` - the role refuses to harden a host with no replacement login

The `access` role SHALL, before it edits an sshd file, find the non-root
accounts in the groups of `lagrange_sudo_groups` that hold at least one
authorized key in the files `sshd -T -C user=NAME` names, and SHALL fail with a
message that names the groups and says no replacement login exists when it
finds none. It SHALL edit no file in that case. This guard SHALL apply in
addition to `lagrange_admin_verified`.

#### Scenario: only root holds a key {#deployment/FR-573/S1}
- **GIVEN** a host whose only authorized key belongs to `root`, and a `dev2` account in group `sudo` with an empty `authorized_keys`
- **WHEN** the `sshd` tasks run with `lagrange_admin_verified` true
- **THEN** the play fails naming group `sudo` and the missing replacement login, and every sshd file keeps its bytes

#### Scenario: a sudo account holds a key {#deployment/FR-573/S2}
- **GIVEN** the host of S1 where `dev2` holds an ssh key
- **WHEN** the `sshd` tasks run
- **THEN** the play passes the guard and edits the files as `deployment/FR-572` says
