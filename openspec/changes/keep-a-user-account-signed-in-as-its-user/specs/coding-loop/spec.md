## ADDED Requirements

### Requirement: `coding-loop/FR-1892` - a hold or sign-in state of a directory no profile row names is dropped when the pool loads

When a turn loads a pool of host profile accounts (`coding-loop/FR-240`), and when a run starts, the loop SHALL lift every standing `limit:` hold and delete every kept sign-in state (`coding-loop/FR-1657`) whose account directory no row of the pool names, and log each dropped one once. A pool of the loop's default account (no profile accounts) SHALL drop nothing.

#### Scenario: a row that moved to a user's sign-in leaves no hold behind {#coding-loop/FR-1892/S1}
- **GIVEN** a profile whose row `dev2` names the directory `old`, a not-signed-in hold and a no-sign-in state on `old`, and a quota hold on the named directory `one`
- **WHEN** the profile file is rewritten so `dev2` names the user `dev2`, and a turn runs twice
- **THEN** the first turn lifts the hold on `old`, deletes its state, logs each once, and keeps the hold on `one`; the second turn logs nothing about `old`; a default-account pool drops nothing

### Requirement: `coding-loop/FR-1893` - a user account's sign-in check runs as that user and reads only the exit status

The sign-in check of an account naming a Unix user (`Lagrange.Loop.Preflight.sign_ins/3`) SHALL run the agent CLI's `auth status` as that user through `sudo -n lagrange-as USER`, the path the account's turns take, with the account's environment unset as a turn unsets it, and SHALL read only the exit status: 0 is signed in, 1 is not signed in, and any other status, a refused sudo among them, is unknown. Its output SHALL NOT be read.

#### Scenario: the check of a user account {#coding-loop/FR-1893/S1}
- **GIVEN** a pool row naming the user `dev2`, a fake sudo that records its arguments and a fake CLI that prints a signed-in answer and exits with a set status
- **WHEN** the check runs with the CLI exiting 0, 1 and 2, and once with sudo refusing
- **THEN** the answers are signed in, not signed in, unknown and unknown, and sudo was called as `-n /usr/local/bin/lagrange-as dev2 sh -c` with `env -u CLAUDE_CONFIG_DIR` before `claude auth status --json`

### Requirement: `coding-loop/FR-1894` - a user account is held as signed out only on a sign-in answer

An account naming a Unix user SHALL be held as not signed in, or kept as having no sign-in, only on the agent CLI's own not-signed-in answer, from a turn or from the check of `coding-loop/FR-1893`. A turn or check that fails for any other reason (a refused sudo, a CLI not found, an exit with no result) SHALL leave no sign-in hold and no kept state.

#### Scenario: a user account's turn fails before the CLI answers {#coding-loop/FR-1894/S1}
- **GIVEN** a pool of one row naming the user `dev2`
- **WHEN** its turn ends `{:agent_exit, 1, "sudo: a password is required"}`, and then a turn answers not signed in
- **THEN** the first leaves no hold on `~dev2/.claude` and no kept state, a not-found CLI is no sign-in answer for it, and the second holds it as signed out

### Requirement: `coding-loop/FR-1895` - a run's pool follows the host profile file

Each load of a run's account pool SHALL read the `accounts` of the host profile file the run was started with as the file holds them at that moment, so a run started before a row changed takes its next turn on the changed row. A file that no longer reads SHALL leave the rows loaded at the run's start.

#### Scenario: a running loop sees a row move to a user's sign-in {#coding-loop/FR-1895/S1}
- **GIVEN** a profile loaded with row `dev2` naming the directory `old`
- **WHEN** the file is rewritten so `dev2` names the user `dev2`, and later rewritten so it does not read
- **THEN** the pool's `dev2` is the user's sign-in `~dev2/.claude`, and after the broken write the start's rows again
