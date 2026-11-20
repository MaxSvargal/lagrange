## Context

See proposal.md, Why. `LagrangeGen.TestHygiene` holds the rows the
`source_rules` gate applies to every test tree; a row refuses a hit on an
added line and counts existing hits against `test.ceiling`.

## Decisions

- **D1. A regex row, line-based.** It matches `["init"` followed by `]`, a
  quoted flag or a variable, `~w(init` followed by flags or the closing
  delimiter, and `git init`; a line that also names `-b` or
  `--initial-branch` is excepted. Alternative: an AST walk of
  `System.cmd/3` calls. Rejected: fixtures call git through a dozen local
  helpers (`git!/2`, `git.(args)`, `run!/3`), and shell text in heredocs has
  no AST. The `["init", "api_retry", ...]` subtype lists do not match
  because a bare word follows.
- **D2. Isolation in `Recorder.attach/0`.** It is the one call every package
  test VM makes before its first test (`Gatehouse.Tests.Lanes` refuses a
  lane run whose helper skips it). `GIT_CONFIG_GLOBAL` pointing at
  gatehouse's `priv/test_gitconfig` replaces the user and XDG files,
  `GIT_CONFIG_NOSYSTEM=1` the system file. The shipped file holds only
  `user.name` and `user.email`, the identity the host's global file used to
  give. Alternative: `/dev/null` plus `GIT_AUTHOR_*` variables. Rejected: the
  variables override a fixture's own `-c user.name=Ana` (MEASURED 2026-11-21:
  `Gatehouse.BookkeepingDebtInitTest` read `@test` where it set `@ana`).
  Alternative: set the variables in each gate step that runs a suite.
  Rejected: a person's `mix test` in a package would still read the host.
- **D3. Both, not one.** Isolation alone makes the default branch `master`
  on every host, so a fixture that pushes `main` fails everywhere instead of
  somewhere; the row keeps the branch explicit so it survives git's own
  default change.

## Risks

- A test that needed a global setting (a credential helper, `safe.directory`
  for a tree another user owns, a `url.insteadOf`) now fails on every host.
  It is the test to fix: it read the host.
