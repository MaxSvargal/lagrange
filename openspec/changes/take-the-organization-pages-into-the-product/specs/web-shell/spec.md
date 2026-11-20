## MODIFIED Requirements

### Requirement: `web-shell/FR-410` — one router call mounts the extensions' routes

A product's router SHALL be able to mount every registered extension's
routes with one call, each at the path its extension declares. A declared
inbound webhook source with no mounted route SHALL stop the boot, naming the
source. The call SHALL mount no organization, invitation or export page;
those are the product's.

#### Scenario: the platform routes mount {#web-shell/FR-410/S1}
- **WHEN** a product router calls the mount once
- **THEN** sign-in and inbound webhook routes answer at their declared paths, and `/organizations`, `/invitations/:id` and `/exports/:token` are not mounted

#### Scenario: an unrouted inbound source stops the boot {#web-shell/FR-410/S2}
- **WHEN** a product declares an inbound `telegram` source and its router mounts no extension routes
- **THEN** the boot stops naming `telegram`

## ADDED Requirements

### Requirement: `web-shell/FR-446` — a product's pages bind a session through one helper

The kit SHALL give a product's organization and invitation pages one call
that binds the session to an organization the platform admits, emits the
binding telemetry and answers where to go next, and SHALL answer the HTTP
status for a refused binding or a refused organization creation.

#### Scenario: a member enters an organization {#web-shell/FR-446/S1}
- **GIVEN** a member of an organization whose session stored a `:return_to`
- **WHEN** the product's page enters that organization
- **THEN** the session is bound to it, the binding is announced, and the answer is the stored path, taken out of the session

#### Scenario: a refused binding leaves the session alone {#web-shell/FR-446/S2}
- **WHEN** a person who is not a member enters an organization
- **THEN** the answer names the refusal, its status is 403, and the session names no organization

#### Scenario: a refused name comes back bounded {#web-shell/FR-446/S3}
- **WHEN** the creation form is built from a name longer than the bound
- **THEN** it holds the name cut to the bound
