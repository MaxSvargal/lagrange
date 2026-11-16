## ADDED Requirements

### Requirement: `deployment/FR-397` - the host role hands every gate and loop VM its seats and busy-wait flags

The `loop_host` role SHALL carry two settings into every entry that
starts gate, test or loop VMs on the host: `lagrange_vm_seats` (default:
the host's vCPU count) and `lagrange_vm_busy_wait` (`off` writes
`+sbwt none +sbwtdcpu none +sbwtdio none`, `default` writes nothing). It
SHALL write them into each prepush account's `prepush.env` and each
lane-gate repository's `lane-gate-<repo>.env`, and as `GATEHOUSE_SEATS`
and `ERL_AFLAGS` in a marked block of the account's
`~/.config/lagrange/loop.env`, keeping every line outside the block and
the file's mode. `lagrange-prepush` and `lagrange-lane-gate` SHALL start
their unit with `GATEHOUSE_SEATS` and `ERL_AFLAGS` set from those values
when they are not empty, and SHALL leave each unset when its value is
empty. The role SHALL NOT write `+S` anywhere. `lagrange_vm_seats: 0`
SHALL write no seats and `lagrange_vm_busy_wait: default` no flags, and
with both the role SHALL remove its block from `loop.env`.

#### Scenario: the three places get the seats and the flags {#deployment/FR-397/S1}
- **GIVEN** a local play of the role for one account with a repository marked prepush, 16 vCPUs, `lagrange_vm_busy_wait: off` and no `lagrange_vm_seats`
- **WHEN** the play converges
- **THEN** `prepush.env` and `lane-gate-<repo>.env` hold seats `16` and the three busy-wait flags, `loop.env` holds `GATEHOUSE_SEATS=16` and that `ERL_AFLAGS` between the role's markers with mode 0600, and none of the three files holds `+S`

#### Scenario: the entries pass the values to their unit {#deployment/FR-397/S2}
- **GIVEN** the converged account of S1 and stub `systemd-run` and `mix` that record the environment `mix` starts with
- **WHEN** `lagrange-prepush` and `lagrange-lane-gate` each start one run
- **THEN** both recorded environments hold `GATEHOUSE_SEATS=16` and `ERL_AFLAGS=+sbwt none +sbwtdcpu none +sbwtdio none`

#### Scenario: off writes nothing and keeps hand lines {#deployment/FR-397/S3}
- **GIVEN** the converged account of S1 with a hand line `FOO=1` above the block in `loop.env`
- **WHEN** the play converges again with `lagrange_vm_seats: 0` and `lagrange_vm_busy_wait: default`, and both entries start one run
- **THEN** `loop.env` holds `FOO=1` and no block, the two env files hold empty seats and flags, and neither recorded environment holds `GATEHOUSE_SEATS` or `ERL_AFLAGS`
