## ADDED Requirements

### Requirement: `deployment/FR-2029` - sshd has a brute-force guard that never bans the fleet

The `access` role SHALL install fail2ban and a jail for sshd that bans an address after 3 failed attempts within one day, for one hour that grows with each repeated ban up to four weeks. The jail SHALL never ban loopback, the address of any host in the fleet file, or an address in `lagrange_ssh_guard_allow`. The fleet's derived values SHALL carry every fleet host's address as `addresses`.

#### Scenario: the jail and its allowlist {#deployment/FR-2029/S1}
- **GIVEN** a fleet file with hosts at 130.17.17.61, 178.172.172.255 and 217.194.148.240, and `lagrange_ssh_guard_allow` holding 198.51.100.7
- **WHEN** the role renders its sshd jail from the values derived for 130.17.17.61
- **THEN** the jail is enabled with `maxretry = 3`, `findtime = 1d` and `bantime.increment = true`, and its `ignoreip` is exactly `127.0.0.1/8 ::1 130.17.17.61 178.172.172.255 217.194.148.240 198.51.100.7`

### Requirement: `deployment/FR-2024` - sshd lets in only the accounts the roles manage and the named people

On a loop host, or a host that sets `lagrange_ssh_extra_users`, the hardening drop-in SHALL hold one `AllowUsers` line naming the converge's own login, the loop owner, the loop operator, the agent accounts of `lagrange_loop_claude_accounts` and each entry of `lagrange_ssh_extra_users`, and never `root`. Before writing the drop-in the converge SHALL print what AllowUsers adds and removes, or that it is unchanged. It SHALL stop, changing no file, with a message naming each account and `lagrange_ssh_extra_users`, when an account holding a non-empty `authorized_keys` under the homes root is not in the list. The drop-in SHALL be written only when `sshd -t` accepts it. Any other host SHALL get no `AllowUsers` line.

#### Scenario: no managed account is locked out {#deployment/FR-2024/S1}
- **GIVEN** a loop host converged as `dev1` with loop owner `loop`, operator `loopops`, an agent account of user `claude3`, `lagrange_ssh_extra_users` of `dev2`, `vetin` and `root`, and `dev2` holding a key
- **WHEN** the role writes the drop-in
- **THEN** `sshd -t` accepts it, `sshd -T` allows exactly `dev1 loop loopops claude3 dev2 vetin`, and it still says `PermitRootLogin no`

#### Scenario: a converge that would lock someone out stops {#deployment/FR-2024/S2}
- **GIVEN** the host of S1 where `eve` also holds a key under the homes root, and an existing drop-in
- **WHEN** the role runs
- **THEN** the play fails saying AllowUsers would lock out `eve` and naming `lagrange_ssh_extra_users`, and the drop-in keeps its bytes

#### Scenario: the change is printed first {#deployment/FR-2024/S3}
- **GIVEN** a drop-in that allows `loop olduser`
- **WHEN** the role runs, and then runs again
- **THEN** the first run prints `AllowUsers: adds dev1 loopops claude3 dev2 vetin; removes olduser`, and the second prints `AllowUsers: unchanged`

#### Scenario: a host that is no loop host {#deployment/FR-2024/S4}
- **GIVEN** a host with no loop owner and no `lagrange_ssh_extra_users`, where an account holds a key
- **WHEN** the role writes the drop-in
- **THEN** the drop-in holds no `AllowUsers` line
