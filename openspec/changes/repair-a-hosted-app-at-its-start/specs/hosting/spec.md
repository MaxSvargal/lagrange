## ADDED Requirements

### Requirement: `sandbox/FR-316` — an application's start runs its pending migrations after a live deployment

When the environment's last deployment went live and no deployment is under way, an application's start SHALL run the application's pending migrations before it serves, in the mix environment of what it serves: `prod` for a release start, the start's own for a source start. A compile that fails SHALL NOT stop the server from starting. A migration that fails SHALL NOT stop the start: the server SHALL start on the database as it is, the migration's output SHALL be left in the application's log, and once the application answers, the site's records SHALL carry one `migration_failed` record with the end of that output, credentials redacted, for the owner and the agent. Migrations that run longer than 300 s SHALL count as failed. A failed migration SHALL NOT settle the sandbox failed. The start SHALL return without waiting for the migrations. A start with no live deployment, or during a deployment, SHALL NOT migrate, and a start whose deployments cannot be read SHALL NOT migrate and SHALL say so in the application's log.

#### Scenario: a start after a live deployment migrates before it serves {#sandbox/FR-316/S1}

- **GIVEN** an environment whose last deployment went live
- **WHEN** its application starts
- **THEN** the application compiles, then migrates, then serves
- **AND** a release start migrates under `MIX_ENV=prod`, the environment its release was built in

#### Scenario: a migration that fails still serves the application and records the failure {#sandbox/FR-316/S2}

- **WHEN** the pending migrations fail at a start
- **THEN** the server starts and the sandbox stays `running`
- **AND** the application's log holds the migration's output
- **AND** once the application answers, one successful start record carries `migration_failed` and the output, with credentials redacted
- **AND** migrations still running after 300 s count as failed

#### Scenario: a compile that fails still starts the server {#sandbox/FR-316/S3}

- **WHEN** the compile before the migrations fails
- **THEN** no migration runs
- **AND** the server starts and shows the compile error as before

#### Scenario: a start with no live deployment does not migrate {#sandbox/FR-316/S4}

- **WHEN** an application starts in an environment never deployed, or with a deployment under way, or whose last deployment failed, or whose deployments cannot be read
- **THEN** no migration runs at the start

### Requirement: `sandbox/FR-317` — a dependency whose build failed is rebuilt once at the start

When an application's compile or launch at its start fails, before the server booted, naming a dependency whose build is broken, the start SHALL remove that dependency's builds, SHALL say so in the application's log, and SHALL run the step once more. A failure that names no dependency, or names one only after the server booted, SHALL NOT be retried.

#### Scenario: a broken dependency build is removed and the start runs again {#sandbox/FR-317/S1}

- **GIVEN** a workspace holding a build of dependency `foo` that fails
- **WHEN** the application starts
- **THEN** every build of `foo` is removed, other dependencies' builds are kept, and the step runs a second time
- **AND** the log names `foo`

#### Scenario: a failure that names no dependency runs once {#sandbox/FR-317/S2}

- **WHEN** the application's launch fails without naming a dependency, or names one only after the server booted
- **THEN** it is not run again and no build is removed

### Requirement: `sandbox/FR-318` — a workspace takes only a complete prebuilt set

The host's build of the prebuilt dependency set SHALL write a completion marker holding a checksum of the set's `mix.lock` after the set is complete. An application's start SHALL copy the prebuilt set into its workspace only when that marker exists and matches the set's `mix.lock`, and the workspace has no `mix.lock` or the same one, and SHALL say on its error output when it does not copy.

#### Scenario: a complete set is copied {#sandbox/FR-318/S1}

- **GIVEN** a prebuilt set whose marker matches its lock
- **WHEN** an application starts with an empty workspace build
- **THEN** the set's dependencies and builds are copied into the workspace

#### Scenario: a set with no marker, or a lock that moved, is not copied {#sandbox/FR-318/S2}

- **WHEN** the prebuilt set is missing, has no marker, its lock no longer matches its marker, or the workspace's lock differs from the set's
- **THEN** nothing is copied into the workspace
- **AND** the start says the set was not copied
