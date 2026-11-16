## Context

See proposal.md, Why. Each of the three tasks is a `command` whose
`changed_when` reads lines the script prints.

## Decisions

- D1. `is-enabled` exits 0 for `enabled`, `enabled-runtime`, `static`,
  `indirect`, `alias` and `generated`. The retire script reads the printed
  state and takes only `enabled*`, `linked*` and `alias` as enabled; a
  static or indirect unit counts only when it is active.
- D2. The plugin script reads `installed_plugins.json` and
  `known_marketplaces.json` again after each `claude plugin` call and prints
  `changed:` only when the entry differs from before the call. The command
  still runs on a plugin recorded at another commit.
- D3. The sharing script keeps its repair of entries and prints them as
  `repaired:`. `changed:` stays for the directory-level state: the
  `core.sharedRepository` value and the ACL of a directory on the path
  to the home. The checkout directory's own group and mode count as the
  directory-level state, so a first converge still reports it.
  Assumption, unverified on the host: the third task's repeat change on
  dev1 came from entries the running loops created; a read of the host after
  this lands confirms or refutes it.
