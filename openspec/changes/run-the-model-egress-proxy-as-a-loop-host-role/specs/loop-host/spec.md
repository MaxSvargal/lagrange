## ADDED Requirements

### Requirement: `deployment/FR-2208` - the egress_proxy role runs the model egress proxy unprivileged, its credentials kept on the host

With `lagrange_egress_proxy` set on a loop host, the `egress_proxy` role SHALL
run the model egress proxy (mihomo) as the unit `lagrange-egress-proxy.service`
under the system account `lagrange-egress`, which has no login shell, holds no
capability, and cannot gain privileges (`NoNewPrivileges=yes`, an empty
`CapabilityBoundingSet=`). The unit SHALL restart always. The proxy SHALL listen
on `127.0.0.1` only, on the inventory's `port` (over 1024), and SHALL answer
its controller on a unix socket in a directory only `lagrange-egress` can
enter, with no controller on a TCP port.

The role SHALL template the proxy's main configuration, which holds no
credential, and SHALL NOT template the upstream credentials: they live in a
host-local provider file (`upstream.yaml`, mode 0600, owned by
`lagrange-egress`) that neither the repository nor the inventory holds. When
the provider file is absent and the inventory names a hand-made configuration
(`adopt_config`), the role SHALL copy that configuration's `proxies:` entries
into the provider file on the host, printing no entry and logging no value;
the hand-made file stays as it was. When the provider file is absent and
nothing can be adopted, the converge SHALL fail and name the file to write.
An existing provider file SHALL never be rewritten.

The role SHALL test the configuration with the proxy's own check before it
starts or restarts the unit; a configuration the check refuses SHALL fail the
converge and leave the running proxy as it was. A hand-made unit the inventory
names in `retire_unit` SHALL be stopped and disabled before the role's unit
starts, and started again when the role's unit then does not answer on its
port, so the host keeps a proxy. A second converge with nothing changed SHALL
change nothing.

#### Scenario: a hand-made config's two proxies move into the provider file {#deployment/FR-2208/S1}
- **GIVEN** a fixture hand-made configuration holding two `proxies:` entries, a controller secret and rules, and no provider file
- **WHEN** the role converges
- **THEN** the provider file holds the two entries and nothing else, with mode 0600, the converge output holds no entry's server or credential, and the hand-made file is unchanged

#### Scenario: the main config and unit hold no credential and no privilege {#deployment/FR-2208/S2}
- **GIVEN** the same converge
- **WHEN** the templated configuration and unit are read
- **THEN** the configuration binds `127.0.0.1` on the inventory's port, disallows the LAN, names the provider file by path and holds no credential, and the unit runs as `lagrange-egress` with `NoNewPrivileges=yes`, an empty `CapabilityBoundingSet=` and `Restart=always`

#### Scenario: a second converge changes nothing {#deployment/FR-2208/S3}
- **GIVEN** a host the role has converged
- **WHEN** the role converges again
- **THEN** the play reports no changed task and the provider file is the same

#### Scenario: nothing to adopt and no provider file fails closed {#deployment/FR-2208/S4}
- **GIVEN** no provider file, and an `adopt_config` holding no `proxies:` entry
- **WHEN** the role converges
- **THEN** the converge fails naming the provider file to write, and no provider file and no unit are written

### Requirement: `deployment/FR-2209` - the proxy falls back to a second exit through another host

The proxy's one group SHALL be of type `fallback` over the upstream entries of
the provider file, in their order, and then the second exit, with a health
check against the model API (`lagrange_egress_probe_url`) that counts any HTTP
status other than 403 as alive. When the inventory names an exit
(`lagrange_egress_proxy.exit`: the host, its ssh port and the local SOCKS
port), the role SHALL run `lagrange-egress-tunnel.service` under the system
account `lagrange-egress-tunnel`: `ssh -N -D 127.0.0.1:PORT` to the exit host
with the account's own key, made on the host when absent and never copied off
it, `ExitOnForwardFailure=yes`, a server alive interval and `Restart=always`;
the role SHALL print the key's public half for the exit host's inventory. On
the exit host the role SHALL install each key of `lagrange_egress_exit_clients`
for the system account `lagrange-egress-exit`, which has no login shell, as
`restrict,port-forwarding,command="/bin/false",from="ADDR" KEY`, and that
account SHALL be in the hardening drop-in's `AllowUsers`. No address of either
host SHALL be written in the role.

#### Scenario: two upstreams, then the exit, under one fallback group {#deployment/FR-2209/S1}
- **GIVEN** a fixture provider file holding two upstream entries and an inventory exit on SOCKS port 1081
- **WHEN** the role converges
- **THEN** the group is `fallback`, uses the upstream provider before the exit provider, the exit provider holds one `socks5` entry on `127.0.0.1:1081`, and the health check's expected status leaves out 403 only

#### Scenario: the tunnel unit holds the exit and its options {#deployment/FR-2209/S2}
- **GIVEN** an inventory exit `exit.example` on ssh port 22 and SOCKS port 1081
- **WHEN** the role converges
- **THEN** the tunnel unit runs as `lagrange-egress-tunnel` `ssh -N -D 127.0.0.1:1081` to `lagrange-egress-exit@exit.example` with its own key, `ExitOnForwardFailure=yes`, `ServerAliveInterval` and `Restart=always`

#### Scenario: the exit host installs the restricted key {#deployment/FR-2209/S3}
- **GIVEN** `lagrange_egress_exit_clients` holding one key from `192.0.2.10`
- **WHEN** the role converges on the exit host
- **THEN** the exit account's authorized keys hold that key with `restrict,port-forwarding,command="/bin/false",from="192.0.2.10"` and no other option, and a second converge changes nothing

### Requirement: `deployment/FR-2210` - a probe every minute reads each path and fails its unit while one is down

The role SHALL run `lagrange-egress-probe.service` from a timer every minute.
Each run SHALL request the model API through the proxy's port and each member
through the controller's health check, write the result to
`/run/lagrange-egress-probe/status`, replaced whole and readable by every
account, and exit non-zero when the proxy or any member fails. The file SHALL
hold one line per path, `proxy ok|down CODE TIME` and
`member PROVIDER/NAME ok|down DETAIL`, and end with the verdict line
`egress ok|degraded|down EPOCH [what failed]`: `down` when the request through
the port fails or answers 403, `degraded` when the port answers but a member
or the controller fails, `ok` otherwise. The failed unit is the alert: the
loop host's health pass (`deployment/FR-1616`) raises
`unit:system:lagrange-egress-probe.service` with the verdict line as the unit's
last line, and clears it when a later run passes. The probe SHALL send no
credential.

#### Scenario: every path alive {#deployment/FR-2210/S1}
- **GIVEN** a stub model API answering 401 through the port and a stub controller answering a delay for two upstreams and the exit
- **WHEN** the probe runs
- **THEN** it exits 0 and the status ends with `egress ok`

#### Scenario: the exit down, the proxy alive {#deployment/FR-2210/S2}
- **GIVEN** the same stubs with the exit's health check failing
- **WHEN** the probe runs
- **THEN** it exits non-zero, the status names `member exit/` the exit `down`, and ends with `egress degraded` naming it

#### Scenario: a region block through the port {#deployment/FR-2210/S3}
- **GIVEN** the stub model API answering 403 through the port
- **WHEN** the probe runs
- **THEN** it exits non-zero and the status ends with `egress down`

#### Scenario: the health pass names the verdict {#deployment/FR-2210/S4}
- **GIVEN** the role converged with the health pass enabled
- **WHEN** the health service is read
- **THEN** its `LAGRANGE_UNIT_LOGS` pairs `lagrange-egress-probe.service` with the status file, so the unit's finding carries the verdict line

#### Scenario: a dead tunnel reaches the inbox within ten minutes {#deployment/FR-2210/S5}
- **GIVEN** the probe and the health pass's collector with a proxy that answers and an exit whose tunnel is dead
- **WHEN** the probe runs and the next health pass ends, then the tunnel is back and both run again
- **THEN** the orchestrator's inbox holds one alert `unit:system:lagrange-egress-probe.service` with the verdict line naming the exit, and none after the second pass; the probe's wait and wall, a pass under way, the wait between passes and the next pass are at most 600 s together

### Requirement: `deployment/FR-2211` - every launcher of the agent CLI on the host reaches the proxy

The role SHALL write the proxy's address once, in `/etc/lagrange/egress.env`
(`HTTPS_PROXY`, `HTTP_PROXY` and `NO_PROXY` for the loopback names), derived
from the inventory's port. The steward's unit SHALL read that file through a
drop-in, `lagrange-as` SHALL pass its lines to the command it runs, and a
login shell of a member of the loop group SHALL export them. With
`lagrange_egress_proxy` unset, the role SHALL remove the file and the drop-in.

#### Scenario: the steward and the login shells read one file {#deployment/FR-2211/S1}
- **GIVEN** an inventory port 7898
- **WHEN** the role converges
- **THEN** the env file holds `HTTPS_PROXY=http://127.0.0.1:7898`, the steward's drop-in names it as its `EnvironmentFile`, and the profile script exports it for the loop group only

#### Scenario: lagrange-as passes the proxy {#deployment/FR-2211/S2}
- **GIVEN** an env file holding `HTTPS_PROXY=http://127.0.0.1:7898`
- **WHEN** `lagrange-as` runs `env` as an account, with and without mise
- **THEN** the command's environment holds that `HTTPS_PROXY`
