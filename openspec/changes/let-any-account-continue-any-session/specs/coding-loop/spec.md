## ADDED Requirements

### Requirement: `coding-loop/FR-1910` - any account of the pool continues any session

A turn that resumes a session SHALL take its account by the rule of a new turn (`coding-loop/FR-240`): among the accounts with no limit hold and fewer running turns than their `turns`, the one with the fewest running turns, the first in the profile on a tie, whichever account ran the session before. A turn a limit refused SHALL continue the same session on whichever account takes it (`coding-loop/FR-1885`). The loop SHALL keep no record of which account holds a session. This replaces the rule of `coding-loop/FR-240` that a resumed session runs on, and waits for, the account whose directory holds it.

#### Scenario: a resumed session does not wait for the account that made it {#coding-loop/FR-1910/S1}
- **GIVEN** the pool `one` and `two`, a session whose file lies under `two`'s directory, and a hold on `two` for an hour
- **WHEN** the loop resumes that session
- **THEN** the turn runs at once on `one` with that session id, and no wait is told

#### Scenario: a session another user's account started resumes on the loop user's own account {#coding-loop/FR-1910/S2}
- **GIVEN** a pool whose account `own` has no `dir` and is held for one second, and whose account `dev2` names `user: "dev2"`
- **WHEN** a coder turn starts a new session, and after `own`'s hold ends the loop resumes that session
- **THEN** the new turn runs through `sudo -n lagrange-as dev2` and the resumed turn runs on `own`, without sudo, with `--resume` and the same session id

### Requirement: `coding-loop/FR-1911` - a turn opens its session to the loop group

Before and after each turn, as the turn's own Unix user, the agent CLI wrapper SHALL make the turn's project directory, the account's `projects/<slug>` where the slug is the turn's cwd with every character outside `[A-Za-z0-9]` replaced by `-`, and SHALL give the group read and write on it and on every file in it the user owns, with the directory set-group-ID, when the account's `projects` path is a symbolic link (the host's session store, `deployment/FR-1672`). When `projects` is not a link it SHALL change nothing. A failure of this step SHALL NOT fail the turn.

#### Scenario: a turn leaves its transcript open in the store {#coding-loop/FR-1911/S1}
- **GIVEN** a home whose `.claude/projects` links to a store, and a fake CLI that writes its transcript with mode 0600 in the turn's project directory
- **WHEN** a turn runs
- **THEN** the transcript is group-readable and group-writable and the project directory is group-writable and set-group-ID; with a plain `projects` directory instead, the transcript stays 0600
