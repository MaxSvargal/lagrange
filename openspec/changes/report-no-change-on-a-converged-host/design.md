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
- D3. An entry is unshared when its group is not the loop group, when the
  group lacks a bit its owner has (read, write or execute), or when it is a
  directory without set-group-ID. The repair adds exactly the missing bits
  (`g+r`, `g+w`, `g+x`, `g+s`) and every repair reports `changed:`, so real
  drift stays visible. A read-only object (0444) has no owner write bit, so
  it needs no group write. The earlier rule demanded group write on every
  entry; dev1 showed 220 read-only git objects matching it on every run.
  Open: 15 files of `_loop/worktrees/lagrange` at 0755 are created by a
  writer with umask 022. The code names the loop runner and watch as creators
  of the worktree directory, but not which process writes at umask 022
  (the loop units have `UMask=0002`); they stay one honest `changed` until
  the writer is found.
