## ADDED Requirements

### Requirement: `deployment/FR-1616` - the loop host runs the health pass every two minutes

The `loop_host` role, where the steward is enabled, SHALL install
`lagrange-health-units`, a `lagrange-health.service` and a
`lagrange-health.timer` that starts it `lagrange_health_every` (default
`2min`) after its last run ended. The service SHALL run the collector as root first (`ExecStartPre=+`),
which writes for the system and for each loop account `failed-SCOPE.txt`
(`systemctl list-units --failed --plain --no-legend`) and `timers-SCOPE.txt`
(`systemctl show` of the `lagrange*` timers, times in UTC) into the units
directory, each file replaced whole, and `unread-SCOPE.txt` naming the error for
a scope whose `systemctl` fails. It SHALL then run `mix lagrange.loop health
--units DIR` as the steward account in the steward's checkout with the
steward's environment.

#### Scenario: the collector writes each scope {#deployment/FR-1616/S1}
- **GIVEN** a `systemctl` that answers for the system and for `dev1` and fails for `dev2`
- **WHEN** the collector runs for `dev2` and `dev1`
- **THEN** `failed-system.txt`, `timers-system.txt`, `failed-dev1.txt` and `timers-dev1.txt` are written with `TZ=UTC`, the user scope through `--user -M dev1@`, and `unread-dev2.txt` names the error

#### Scenario: the role installs the pass {#deployment/FR-1616/S2}
- **GIVEN** the role's variables for accounts `dev1` and `dev2`
- **WHEN** `health.yml` converges
- **THEN** the collector is executable, the service runs it with `ExecStartPre=+` for `dev1 dev2` and then `mix lagrange.loop health --units /run/lagrange-health` as `lagrange-steward`, and the timer holds `OnUnitInactiveSec=2min`
