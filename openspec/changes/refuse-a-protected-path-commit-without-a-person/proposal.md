## Why

The guard's own files are protected only by the tool hook, which reads
regexes from `config/readonly_paths.txt` and sees only an agent's tool
calls. In git nothing checks them: the `:readonly` step
(`packages/gatehouse/lib/gatehouse/readonly.ex:25`) blocks only the agent
actor and reports for anyone else
(`packages/gatehouse/lib/gatehouse/actor.ex:72`), and neither Lagrange's
nor RESHER's `.gatehouse.exs` sets `readonly:`, so the step has nothing
to check. A commit made through a shell, a script or a person's terminal
can change `.gatehouse.exs`, `.claude/hooks/`, `.githooks/` or the list
itself, and the push hook only runs `mix openspec.check`
(`packages/gatehouse/priv/githooks/pre-push:36`). The owner's rule is
that such commits carry `Approved-By: person`; today that is a
convention.

## What Changes

- **A protected-path commit needs the trailer, for every actor
  (`gates/FR-065`).** `protected: [paths: [...]]` in `.gatehouse.exs`
  names globs, and the guard's own files are always in it: the
  configuration file, the paths list, the git hooks directory and the
  tool hooks directory. The commit-msg hook refuses a commit that stages
  a protected path without an `Approved-By: person` trailer, naming the
  paths. The pre-push hook refuses a push whose new commits include such
  a commit, naming the commit and the paths.
- Once `know-who-drives-the-loop` lands, the trailer counts only on a
  commit whose signature that change verifies.

## Non-Goals

- Changing what the `:readonly` step does for specs and contracts.
- The tool hook: it stays as the early guard for agents.
- Signing commits (`know-who-drives-the-loop`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-065` (added).

## Impact

- `packages/gatehouse/priv/githooks/commit-msg` and `pre-push`: one call each.
- `packages/gatehouse/lib/`: the protected-path check over staged paths and over a commit range.
- `./.gatehouse.exs` and RESHER's `.gatehouse.exs`: `protected: [paths:]`.

## Metric

`protected_path_commits_without_trailer`, lower: commits on main in a
week that change a protected path and carry no trailer, counted by
`git log`. Falsified if one lands after the change.
