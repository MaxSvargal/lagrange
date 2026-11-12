## Context

`Lagrange.Loop.Staging.prepush/3` reads the `prepush` verdict of the head's
tree; with none it calls `grade/4`, which moves the scratch worktree to the
head (`scratch/3`: `git worktree add` or `checkout --force` and `clean -fdx`
keeping `/deps` and `/_build`) and runs `Gate.check(dir, "prepush", base)`.
A loop worktree is prepared by `Worktree.create/5`: `LaneNew.node_modules/3`,
then `Worktree.prepare/1`.

## Decisions

### D1. The same preparation as a loop worktree

`grade/4` calls `LaneNew.node_modules(root, dir)` and
`Worktree.prepare(dir, cmd: opts[:cmd])` before the gate. `prepare` gains an
option `:cmd`, the runner `Staging` already takes for its deploy commands,
so tests script the mix commands; the default stays `System.cmd/3`.

### D2. A run that graded nothing is no verdict

A check is the tree's verdict when it passed, or when it names a failing
step and no `environment` kind. A failed preparation, an `environment` run
(`testing/FR-1059`) and a failed run with no failing step (mix stopped
before the gate printed a step) are not: no `Verdicts.record`, a wait.

### D3. Backoff in the event log

Each ungraded try records `staging_not_graded` with the commit, the reason
and the output's last lines. The next try of that head waits
`min(5 * 2^(n-1), 60)` minutes after the newest of its n events. State lives
in the loop's event log, so a restarted watch keeps the backoff and
`mix lagrange.loop log --staging` shows each try.

## Reuse record

- `Lagrange.Loop.Worktree.prepare/1` and `Gatehouse.OpenSpec.LaneNew.node_modules/3`:
  reused, not copied.
- `Lagrange.Loop.Gate.parse/2`: its `failing` and `environment` fields
  already tell a graded run from one that graded nothing.
- `Lagrange.Loop.Store.Event`: the backoff's state.

## Enforcement

`coding-loop/FR-320` scenarios in
`packages/lagrange_loop/test/lagrange/loop/staging_test.exs`, run by
`package_tests`; S1 and S3 use a gate script that fails without `deps/`.

## Risks

- A head whose own code does not compile fails preparation at `mix compile`
  and waits with backoff instead of recording `failed`. Staging still does
  not deploy it, and the reason names the step.
