## ADDED Requirements

### Requirement: `testing/FR-12196` - a full test server no run uses is replaced by the next run

A run that finds the shared test server refusing connections for lack of
space SHALL, when no client backend runs on it, remove that server and start
a new one. It SHALL NOT remove a server a client backend runs on. Before a
run clones a template it SHALL drop the least recently used templates, never
the one it clones, until the free space holds twice the largest template
(or no other template is left to drop). A test server's idle watch SHALL
count its client backends without connecting to it.

#### Scenario: a full server no run is connected to is replaced {#testing/FR-12196/S1}
- **GIVEN** a test server with a full tmpfs that answers `No space left on device` to a new connection, and no connected run
- **WHEN** a run asks for its database
- **THEN** it gets one on a new server, with no person acting

#### Scenario: a full server a run is connected to stays {#testing/FR-12196/S2}
- **GIVEN** the same full server with one run connected
- **WHEN** a second run asks for the server
- **THEN** the server and the first run's database stay, and the second run gets a new server once the first has ended

#### Scenario: templates give way to clones {#testing/FR-12196/S3}
- **GIVEN** a test server whose templates leave room for one clone
- **WHEN** four runs clone one built template
- **THEN** each gets its database, and that template is still there

#### Scenario: the idle watch asks the server nothing {#testing/FR-12196/S4}
- **WHEN** the entrypoint of a pooled test server is built
- **THEN** its idle watch counts the client backends from the process titles and runs no query
