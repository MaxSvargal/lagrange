## ADDED Requirements

### Requirement: `testing/FR-9172` - a run reaches its test server through the server's Unix socket

On Linux a test server the test kit starts SHALL mount a host directory, `lagrange-test-pg/NAME` under `XDG_RUNTIME_DIR` (else the temporary directory), at `/var/run/postgresql`. A run SHALL connect through the socket that directory holds, and the run's URL SHALL name it in its `socket` parameter, which the kit's repo, role and template connections SHALL use. A server without that socket, or whose socket does not answer, SHALL be reached over its published TCP port, as before. Elsewhere no directory SHALL be mounted.

#### Scenario: the socket directory is mounted and named {#testing/FR-9172/S1}
- **GIVEN** a test server named `pg` on Linux
- **WHEN** its `docker run` arguments are built and a run URL carries `socket=PATH`
- **THEN** the arguments mount `lagrange-test-pg/pg` at `/var/run/postgresql`, and the URL's connection options hold `socket: PATH`
