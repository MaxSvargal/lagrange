## Context

`tasks/repo.yml` reads `is-enabled` and `is-active` once and acts only
when the pair is not `11`. The registered results of the fast-forward
(`lagrange_repo_merged`) and the setup (`lagrange_repo_setup`) already
say whether the code or profile moved.

## Decisions

### D1. Restart when the code moved and the unit is active

The condition is the setup ran with status 0, or the merge ran with
status 0, and the unit file exists, `watch` is set and the unit reads
active. A stopped or disabled unit is started by the existing
`enable --now` task, which already runs the new code, so it is not
restarted as well. A failed setup leaves the unit alone, as before.

### D2. The restart is named, not raised

Like the setup (`deployment/FR-253`), a failed `daemon-reload` or
`restart` is a `warning:` naming the account and the unit, and the
converge goes on.

### D3. No drain

`Restart=on-failure` and the default kill mode end a turn in progress.
The next `mix lagrange.loop watch` start marks the loop whose owner pid
is gone `orphaned` and failed, keeps its branch and worktree, and
dispatches the change again. Draining would need a runner stop signal
that does not exist; this change adds none.
