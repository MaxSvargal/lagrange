## ADDED Requirements

### Requirement: `coding-loop/FR-1990` - the watch runs on the settings it can read and names the keys it cannot

The watch SHALL read the base's `.gatehouse.exs` with the top-level keys
its running code does not know left out, and SHALL go on starting work on
the keys it knows. While such keys exist, the `pin:<base>` item SHALL name
them, the running Lagrange version and that a pin raise reads them, and the
item SHALL close on the first tick that reads no unknown key. A known key
whose value the running code refuses SHALL still hold the watch with the
reason of today. The commit gate SHALL keep refusing an unknown key.

#### Scenario: an unknown top-level key does not hold the watch {#coding-loop/FR-1990/S1}
- **GIVEN** a base whose `.gatehouse.exs` holds the known `loop:` settings and a top-level key `rule_checks:` the running code does not know, and a startable change
- **WHEN** the watch ticks
- **THEN** it starts a loop for the change, and the open `pin:main` item names `:rule_checks` and the running version

#### Scenario: a refused value of a known key still holds {#coding-loop/FR-1990/S2}
- **GIVEN** a base whose `.gatehouse.exs` sets `loop: [standing: [overflow: :never]]`
- **WHEN** the watch ticks
- **THEN** it starts nothing and the `pin:main` item reads "not readable by the running code"

#### Scenario: the item closes when the key is known {#coding-loop/FR-1990/S3}
- **GIVEN** the state at the end of S1
- **WHEN** the base drops `rule_checks:` and the watch ticks
- **THEN** no `pin:main` item stays open

#### Scenario: the commit gate stays strict {#coding-loop/FR-1990/S4}
- **GIVEN** a `.gatehouse.exs` with a top-level key no loaded code knows
- **WHEN** `Gatehouse.Config.load/1` reads it
- **THEN** it raises an `ArgumentError` that names the key
