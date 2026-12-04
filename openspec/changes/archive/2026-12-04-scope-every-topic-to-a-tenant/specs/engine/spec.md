## ADDED Requirements

### Requirement: `engine/FR-618` - a live topic belongs to one tenant

A run's, an image batch's and a host request's live topic SHALL name its
tenant, and the engine SHALL join a process to a topic only for the tenant
the topic names. A process that subscribed for one tenant SHALL receive no
event of another.

#### Scenario: a run's events reach its own tenant {#engine/FR-618/S1}
- **WHEN** two tenants each follow a run, and one run emits an event
- **THEN** only the follower of that run's tenant receives it

#### Scenario: a topic of another tenant is refused {#engine/FR-618/S2}
- **WHEN** a process joins a topic with a tenant the topic does not name
- **THEN** it is refused and subscribed to nothing

#### Scenario: a nil tenant cannot widen a run's topic {#engine/FR-618/S3}
- **WHEN** an event has no tenant of its own
- **THEN** it is published on its run's tenant's topic

#### Scenario: a project's news is on its tenant's topic {#engine/FR-618/S4}
- **WHEN** a host request is created for a project
- **THEN** a subscriber of the same project under another tenant hears nothing
