## ADDED Requirements

### Requirement: `platform/FR-339` - an extension fails apart from the platform and the others

The platform SHALL run each extension's children under a supervisor of that
extension's own, with its own restart intensity. When an extension's
supervisor gives up, the platform SHALL start it again after a delay and
SHALL log it, and the platform's own processes and the other extensions'
SHALL go on. A supervisor that cannot start at boot SHALL stop the boot. A
process the platform starts SHALL run under a heap bound the product may set
or turn off, and a process over it SHALL be ended and logged.

#### Scenario: a crash loop stays in its extension {#platform/FR-339/S1}
- **WHEN** one extension's child crashes faster than its supervisor allows
- **THEN** the platform's supervisor, the repo and another extension's children keep their processes

#### Scenario: the extension comes back {#platform/FR-339/S2}
- **WHEN** an extension's supervisor gave up and the cause is gone
- **THEN** the extension's children run again without a restart of the node

#### Scenario: a child that cannot start at boot stops the boot {#platform/FR-339/S3}
- **WHEN** an extension's child refuses to start at boot
- **THEN** the platform's start fails and names the extension

#### Scenario: a growing process is ended alone {#platform/FR-339/S4}
- **WHEN** a process the platform started grows past the bound
- **THEN** that process ends and its supervisor starts another
