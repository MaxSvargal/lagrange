## ADDED Requirements

### Requirement: `web-shell/FR-410` — one router call mounts the extensions' routes

A product's router SHALL be able to mount every registered extension's
routes with one call, each at the path its extension declares. A declared
inbound webhook source with no mounted route SHALL stop the boot, naming the
source.

#### Scenario: the platform routes mount {#web-shell/FR-410/S1}
- **WHEN** a product router calls the mount once
- **THEN** sign-in, organization, invitation and inbound webhook routes answer at their declared paths

#### Scenario: an unrouted inbound source stops the boot {#web-shell/FR-410/S2}
- **WHEN** a product declares an inbound `telegram` source and its router mounts no extension routes
- **THEN** the boot stops naming `telegram`
