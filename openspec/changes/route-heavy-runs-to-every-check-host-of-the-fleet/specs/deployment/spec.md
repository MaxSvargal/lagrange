## ADDED Requirements

### Requirement: `deployment/FR-484` - the fleet writes a workstation's seats

`mix host.fleet seats`, run where `mix host.fleet` finds the fleet, SHALL write `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs`, else `~/.config/lagrange/heavy-seats.exs`, in the format of `testing/FR-1437`, naming each check host of the fleet as a seat of each product it holds, with the check host's mirror as the seat's `remote`. A fleet's `workstations` rows, each a `name` and a public `key`, SHALL be authorized with `restrict` on every check host by `LagrangeHost.Fleet.derive/2`, and on no loop host.

#### Scenario: the workstation's seats are the fleet's check hosts {#deployment/FR-484/S1}
- **GIVEN** a fleet with a loop host `dev` (lagrange) and check hosts `a` (lagrange, resher) and `b` (lagrange)
- **WHEN** `mix host.fleet seats` runs with `XDG_CONFIG_HOME` set to a scratch directory
- **THEN** the file there names `a` and `b` for lagrange and `a` for resher, and `dev` for none

#### Scenario: a workstation's key reaches the check hosts only {#deployment/FR-484/S2}
- **GIVEN** a fleet with a workstation row `mac` and the hosts of S1
- **WHEN** the values of `a` and `dev` are derived
- **THEN** `a` authorizes `mac`'s key with `restrict`, and `dev` does not authorize it
