## ADDED Requirements

### Requirement: `coding-loop/FR-1910` - any account of the pool continues any session

A turn that resumes a session SHALL take its account by the one rule a new turn uses (`coding-loop/FR-240`, and whatever later change replaces that rule), whichever account ran the session before; the resume SHALL add no condition of its own. A turn a limit refused SHALL continue the same session on whichever account takes it (`coding-loop/FR-1885`). The loop SHALL keep no record of which account holds a session. This replaces the rule of `coding-loop/FR-240` that a resumed session runs on, and waits for, the account whose directory holds it.

#### Scenario: a resumed session does not wait for the account that made it {#coding-loop/FR-1910/S1}
- **GIVEN** the pool `one` and `two`, a session whose file lies under `two`'s directory, and a hold on `two` for an hour
- **WHEN** the loop resumes that session
- **THEN** the turn runs at once on `one` with that session id, and no wait is told

#### Scenario: a session another user's account started resumes on the loop user's own account {#coding-loop/FR-1910/S2}
- **GIVEN** a pool whose account `own` has no `dir` and is held for one second, and whose account `dev2` names `user: "dev2"`
- **WHEN** a coder turn starts a new session, and after `own`'s hold ends the loop resumes that session
- **THEN** the new turn runs through `sudo -n lagrange-as dev2` and the resumed turn runs on `own`, without sudo, with `--resume` and the same session id

### Requirement: `coding-loop/FR-1911` - a loop turn keeps its session in the host's session store

A turn of a host profile pool whose cwd lies under the profile's `root` (a slot or a loop worktree) SHALL keep its session in the store `<root>/sessions` (`deployment/FR-1672`); a turn with another cwd, or of a pool without a profile, SHALL change nothing. Before the turn, as the turn's own Unix user, the agent CLI wrapper SHALL make `<store>/<slug>` with mode 2770, where the slug is the cwd with every character outside `[A-Za-z0-9]` replaced by `-`, and, when the account's `projects/<slug>` does not exist, SHALL make it a symbolic link to `<store>/<slug>`. When `projects/<slug>` is a real directory, the wrapper SHALL move each of its entries the store does not hold yet into `<store>/<slug>` and replace the emptied directory by the link; this runs only before the turn, when the run starts its only turn in that cwd. A directory it cannot empty SHALL be left and named in one warning. Before and after the turn, when `projects/<slug>` is the link, the wrapper SHALL give the group read and write on every entry of `<store>/<slug>` the user owns. A failure of these steps SHALL NOT fail the turn.

#### Scenario: a loop turn's session lands in the store, open to the group {#coding-loop/FR-1911/S1}
- **GIVEN** a turn with a session store, an account home with a `projects` directory, and a fake CLI that writes its transcript with mode 0600 in the turn's project directory
- **WHEN** the turn runs, once with no project directory yet, once with a real one holding an older transcript, once with a real one whose `memory` the store already holds, and once with no store
- **THEN** the first two leave `projects/<slug>` linking to `<store>/<slug>` (mode 2770) with every transcript group-readable and group-writable there, the older one moved in; the third leaves the real directory and logs `left:`; the last leaves the transcript 0600 in a real directory

#### Scenario: only loop cwds use the store {#coding-loop/FR-1911/S2}
- **GIVEN** a profile pool with root `R`
- **WHEN** a turn runs in `R/slots/r-1/1` and another in a directory outside `R`
- **THEN** the first is given the store `R/sessions` and the second none
