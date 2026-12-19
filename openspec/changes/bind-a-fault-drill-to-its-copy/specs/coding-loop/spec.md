## ADDED Requirements

### Requirement: `coding-loop/FR-10314` - a fault drill acts only on its copy

A fault drill SHALL refuse, injecting nothing, unless the OS user is the copy profile's `user` and its own repo answers on the profile's `database`. Every fault, event and poll of the drill SHALL run on that repo, never the loop's default repo. An alert open when the fault goes in SHALL count as detected at the injection.

#### Scenario: a drill by the wrong user or on the wrong database is refused {#coding-loop/FR-10314/S1}
- **GIVEN** a copy profile naming user `loopdrill` and a database
- **WHEN** the drill runs as another OS user, or with a repo on another database
- **THEN** it is refused, nothing is injected, no drill event is recorded, and no Ash call of the drill runs without the drill's repo

#### Scenario: an alert already open is detected at the injection {#coding-loop/FR-10314/S2}
- **GIVEN** an alert under the fault's key, open before the fault
- **WHEN** the fault is injected and the alert closes
- **THEN** the drill reads detection at 0.0 minutes and the heal from the close
