## Context

See proposal.md, Why. The tree read is `server/main` at `7fcecedd18`.

- `release.sh` runs as three accounts: `build` as `<product>-ci`, `activate` and `rollback` as `<product>-deploy` (the cutover account), and `deploy.sh` calls them through `in_build` and `cutover` (`priv/bin/deploy.sh:195-242`).
- `activate` ends with `cmd_prune_deployed` (`release.sh:513`); `build` ends with `cmd_prune_staged` and pins the sha it just built.
- `remember/1` shifts `previous` to `previous-2` and `step_back/0` shifts back; `prune_dir` pins `previous-2`.

## Evidence

Measured on production host 130 on 2026-12-06, read only (the proposal's Evidence section holds the figures): disk 119G with 1.7G free, so the three trees and logs this change names are what the disk holds.

## Goals / Non-Goals

**Goals:** two releases of a product on disk (serving and previous), no staged duplicate of a sealed release, no build env the next build does not use.

**Non-Goals:** see proposal.md.

## Decisions

### D1. Remove `previous-2`; do not make it a setting

Remove over toggle. `remember/1` writes `previous` only, `step_back/0` and the `PREVIOUS2` link and its pin are deleted, `cmd_rollback` switches to `previous` and leaves no target after it. The `release.sh` header, `lagrange-status`'s `release` item and the `host.deploy` warning go back to one rollback target. The code and tests `keep-two-rollback-targets` built (`release_rollback_depth_test.exs`) are deleted with it.

This reverses an owner request of 2026-11-18, made after one mistake used up the only rollback target. The owner's 2026-12-06 acceptance of "keep two releases" is read as current and previous; it is an open question for the owner whether the 11-18 depth is meant to go (see the hand-back). `LAGRANGE_KEEP_RELEASES=1` keeps one extra release for a host that wants the margin.

### D2. `tidy` runs as the build account after a good cutover

The staged copy and the build tree belong to `<product>-ci`, so removal must run as that account, not in `activate`. `release.sh tidy` removes `releases/<sha>` for each sha whose `deployed/<sha>` exists and has a `COMMIT` file naming it (the sealed copy is there), and `_build/<env>` of the working directory's build tree for each env not named in `LAGRANGE_BUILD_ENVS` (default `prod`, a word list read from the environment or `product.env`). `deploy.sh` calls it through `in_build` after `cutover ... activate` returns 0 and before it exits, so only a successful deploy tidies.

### D3. A tidy failure is a warning

The call is `in_build ... tidy || say "WARNING: ..."`. A failed tidy leaves the files for the next deploy; the deploy's exit status is unchanged. Tolerate, record, retry next deploy.

### D4. The safe set is stated by what stays

`tidy` removes only: `releases/<sha>` with a sealed twin, and `_build/<env>` dirs of non-listed envs. It never touches `deployed/`, `deps`, sources, the listed envs or `/opt/<product>` itself. A sha is validated (`valid_sha`) before its path is built.

### Reuse record

| Candidate | Use |
|---|---|
| `prune_dir` and `cmd_prune_deployed` | adopted: the previous-release pin loses one link |
| `remember/1`, `step_back/0` | adopted: reduced to one link |
| `in_build` and `cutover` in `deploy.sh` | adopted: the tidy call runs as the build account |
| `release_rollback_depth_test.exs` | deleted: its subject goes |
| a cron job on the host | rejected: tidy belongs to the deploy that made the files |

### Enforcement

A `release.sh` test with a temp layout and stubbed `systemctl` (as `release_rollback_depth_test.exs` does) drives `activate`, `rollback`, `prune` and `tidy`; a `deploy.sh` test asserts the tidy runs after a good cutover and its failure does not change the exit status. No host is reached.

## Risks / Trade-offs

- [A second deploy after a failed check loses the rollback target] → the pre-11-18 rule returns, with the warning text restored; `LAGRANGE_KEEP_RELEASES=1` is the margin.
- [A product runs its tests in the build tree's `test` env] → it lists `test` in `LAGRANGE_BUILD_ENVS`; the first build after a tidy compiles it cold once.
- [A tidy runs while another build starts] → the build lock (`build_lock`) is held across build; tidy takes it too, so the two never overlap (task 1.2).

## Migration Plan

1. Ship; the next deploy of each product prunes to two releases and tidies once.
2. Rollback: revert; `previous-2` returns with the 11-18 change.

## Forward review

### Related changes

- `keep-two-rollback-targets` (approved, 1 of 2): its `deployment/FR-428` and the reword of `deployment/FR-200/S2` are superseded; the recommended amendment drops both and its task 1.1 code is deleted here. The orchestrator decides.
- `prune-releases-and-cap-syslog-on-the-host` (approved): the keep-nothing-unlinked default stays.
- `quiet-the-host-logs`, `sweep-idle-slots-and-workspaces` (drafts, this lane): the other disk hygiene.

### Options

Two-way door: a revert or a variable restores the old behaviour.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Two releases plus tidy (chosen) | ~80 lines | none | one rollback target | ~80 |
| Keep three, tidy only | ~50 lines | none | the disk stays tight | ~50 |
| Tidy by cron | ~20 lines | none | runs mid-deploy | ~20 |

Switch if: a failed check after a good cutover is followed by a second deploy; restore `previous-2`.

### Load and time budget

One `find`-free pass over `releases/` and `_build/` per deploy: seconds.

### Complexity

O(entries in `releases/` and `_build/`).

### Resource bounds

None.

### Recursion and re-entry

`tidy` is idempotent; the build lock prevents overlap.

### Failure and degraded mode

See D3.

### Security and tenancy

`tidy` runs as the build account, the owner of the files it removes; the cutover account gains no new right and no sudoers entry changes. The sha in a path is validated before use.

### Public interface

One new `release.sh` command, `tidy`, and one environment word list, `LAGRANGE_BUILD_ENVS`; `previous-2` leaves the `release.sh` interface.

### Observability

`tidy` says each path it removed; `lagrange-status`'s `release` item names current and previous.

### Second and third step

Second: the build tree itself moves off the host's disk to a cache volume. Third: the staged release is built directly into `deployed/`, which removes the copy and the digest recheck.
