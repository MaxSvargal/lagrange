## Why

Which checks a commit or a push runs depends on how a person set up the
checkout. Read on `server/main` at `56e74905a` (design.md, Grounding):

- **Two installers.** Lagrange's `mix.exs` sets `core.hooksPath` and the
  `bookkeeping`, `tasks` and `regenerate` merge drivers inline
  (`./mix.exs:65`, `:102-134`), and its comment says the values repeat
  `Gatehouse.MergeDrivers.config/1`, which `mix.exs` cannot load.
  `Gatehouse.Githooks.install/2` and `merge_driver/2` do the same job.
  `ops/scripts/bookkeeping_merge.exs` and
  `packages/gatehouse/priv/bookkeeping_merge.exs` are two copies of one
  driver (gates review F10).
- **A worktree with no `deps/` runs no hook.** A product's
  `core.hooksPath` is relative and points into
  `deps/lagrange/packages/gatehouse/priv/githooks`. In a fresh worktree
  that directory does not exist, and git runs no hook and says nothing.
- **Hooks parse the config with `sed` and hard-code the trunk.**
  `pre-commit` reads `base:` with a regex (`priv/githooks/pre-commit:21`),
  so a computed base reads as `main`. `pre-push` hard-codes
  `refs/heads/main | refs/heads/master` (`priv/githooks/pre-push:13`)
  (gates review F12).
- **Commit-message rules are shell code.** Subject length 72, mood,
  period, line 2, body width and the Cyrillic rule are `sh` and `awk` in
  `commit-msg` (`priv/githooks/commit-msg:52-110`) and `commit-msg-text`.
  They cannot be configured, run alone or explained (gates review F11,
  message half).
- **A push runs a name a product can shadow.** A non-trunk push runs
  `mix openspec.check` (`pre-push:35-36`). In RESHER that name is an
  alias for `openspec validate --all --strict`, a different check.
- **Stale runner templates.** `priv/runners/{lefthook.yml,.pre-commit-config.yaml,.check.exs}`
  list four steps; no repository uses them.

## What Changes

- **One installer (`gates/FR-043`).** `mix gatehouse.githooks` alone sets
  the hooks path, registers every merge driver from
  `Gatehouse.MergeDrivers` and writes `config.json`. `mix setup` calls
  it. A project that sets `core.hooksPath` or a `merge.*` driver in its
  own `mix.exs` is a finding of `mix gatehouse.githooks --check`.
- **A tracked dispatcher (`gates/FR-044`).** The hooks path is
  `.gatehouse/hooks`, a tracked directory of small generated scripts that
  find this worktree's gatehouse hooks and run them; a missing target
  refuses the commit or push with `run mix setup`.
- **Trunk and base from the resolved settings (`gates/FR-045`).** Hooks
  read `base` and `trunk` from `config.json`; no shipped hook reads
  `.gatehouse.exs`.
- **A `commit_msg` check (`gates/FR-046`).** The message rules become one
  configurable step, run as `mix gatehouse.step commit_msg --file MSG`,
  which the `commit-msg` hook calls.
- **The push hook runs what the settings name (`gates/FR-047`).**
  `githooks: [push: [trunk_gate:, branch_task:]]` names the gate a trunk push needs
  and the task a branch push runs; a project alias that shadows the
  branch task is a finding.

Deleted: `install_git_hooks/1` and `install_merge_driver/1` in Lagrange's
`mix.exs`; `ops/scripts/bookkeeping_merge.exs`; the `sh` and `awk` rules
of `priv/githooks/commit-msg` and the whole of
`priv/githooks/commit-msg-text`; the `sed` read of `.gatehouse.exs` in
`pre-commit`; the `main | master` pattern in `pre-push`;
`priv/runners/`.

This change supersedes the "hooks come from one place" part of
`keep-one-copy-of-the-tooling`; that change will depend on this one.

## Non-Goals

- Which actors the commit hook gates. `pre-commit` gates only agent,
  runner and orchestrator commits (`pre-commit:19-31`); actor policy
  belongs to `know-who-drives-the-loop` and
  `give-every-repository-one-gate-ladder-and-lane-worker`.
- Declared rung properties for the push hook (`rungs: [push: ...]`).
  `give-every-repository-one-gate-ladder-and-lane-worker` replaces the
  configured names of `gates/FR-047` with rungs.
- The verdict a trunk push reads. It stays `mix gatehouse.passed` here;
  `record-one-verdict-per-tree` changes the store behind it.
- The message repair of `commit-msg-repair` (`verification/FR-1100`). It
  keeps running before the check.
- RESHER's own `.githooks/`. RESHER retires it after this lands (a note in
  `let-a-product-run-its-own-development-through-the-loop`).
- Claude Code hooks (`run-every-agent-guard-from-one-hook-entry`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: ADDED `gates/FR-043` to `gates/FR-047`.

## Impact

- `packages/gatehouse`: `Gatehouse.Githooks` (install, check, the
  dispatcher writer), `Mix.Tasks.Gatehouse.Githooks`,
  `Gatehouse.MergeDrivers` (the `bookkeeping` driver joins it), the
  `commit_msg` step module and its schema, `Mix.Tasks.Gatehouse.Step`
  (`--file`), `priv/githooks/{pre-commit,commit-msg,pre-push}`, deletion of
  `priv/githooks/commit-msg-text` and `priv/runners/`.
- Lagrange: `mix.exs` `setup` alias and the two installer functions,
  `ops/scripts/bookkeeping_merge.exs`, `.gatehouse/hooks/` (new, tracked),
  `.gatehouse.exs` (`githooks:`).
- No resource, attribute or migration.

## Consumers

- RESHER: `.githooks/pre-commit` runs its own gate today, and its
  `core.hooksPath` points into `deps/`.
  Cost: one `mix gatehouse.githooks` run and a committed `.gatehouse/hooks/`.
  Escape hatch: a `core.hooksPath` outside any gatehouse is kept, as
  `testing/FR-1002` requires, and `--check` names it.
- Axonn, Reelsberry: the same hooks with the dispatcher in front.
  Cost: one generated directory in the repository.
  Escape hatch: `githooks: [push: [branch_task:]]` names the task a branch push
  runs.

## Depends on

`declare-gatehouse-settings-in-one-schema`: the resolved `config.json` the
hooks read (`gates/FR-039`) and the section schema the `commit_msg` and
`githooks` options are validated by (`gates/FR-036`).
