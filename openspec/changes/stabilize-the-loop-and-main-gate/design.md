## Context

`main` is proved after it moves (`deployment/FR-258`, `FR-262`,
`FR-295`), and every loop start proves its base again
(`coding-loop/FR-239`, `FR-260`). Both proofs run the whole `prepush`,
Docker and role-converge tiers included, so one defect on `main` turns
every proof and every start red until a fix lands. The data is in the
proposal.

## Decisions

### D1. The landing is the proof; `green` moves with `main`

`mix lagrange.land` and the loop's landing (`coding-loop/FR-032`) already
grade the merged tree before they move the base. The landing's gate
becomes one `mix prepush`, `--since origin/green` when `green` is the
merge parent, and its push sets `main` and `green` in one `git push
--atomic` with a lease on each. The lease is the compare-and-swap: a
moved `main` refuses the push, and the landing merges again
(`coding-loop/FR-251`). No mirror code is needed for this: the existing
`lagrange-green` skips a sha `green` already covers, so until task 4.1
deletes it, the post-push proof does nothing for a landed push.

The landing runs where it is started, the Mac or the loop host; one green
`prepush` on the exact tree is the proof either way.

### D2. One night proves everything `prepush` left out

`lagrange-green` loses its request loop and its since-green branch and
runs from `lagrange-green-full.timer` only, as `lagrange-prepush main
<sha> --nightly`: whole `mix prepush`, then `mix test.tiers` with
`integration_docker`, `local_play` and the topology suite's container
variant on. A red night writes `lagrange-green-failed`, which `status`
shows as Red main (`coding-loop/FR-238`), and blocks nothing.

### D3. "Proven" has one meaning

A base is proven when it is `origin/green` or its ancestor. The start
path proves nothing and waits on no prover; the landing grades the result.
This deletes `BaseProof` and four functions of `Preflight`.

### D4. A loop is a unit, not a task in the watch

The watch starts each loop through `systemd-run --user --unit
lagrange-loop-<run>` with `RestartForceExitStatus=75`,
`StartLimitBurst=4` and `StartLimitIntervalSec=infinity`, and reads a
loop's liveness from the unit. `Restart=` stays `no`, so only an exit 75
starts the loop again: an exit 10 (waiting on a person) or 1 (refused)
must not run again, and the start limit counts the first start, so four
starts are the first and three restarts. The unit runs `mix lagrange.loop
run CHANGE --loop RUN`, which reads the options the `watch_started` event
recorded; a start again finds the loop's worktree and continues in it on
the loop's branch. The unit gets no credential on its command line: it
takes the account's `loop.env` as its `EnvironmentFile` and copies the
named variables from the watch's environment by name. When `systemctl`
cannot answer, a loop counts as live, so a manager hiccup starts no
second loop on the same branch. Without `systemd-run` (a Mac) it keeps
`Task.start`. Bounded waits exit 75 and the unit's restart resumes the
loop.

### D5. The clone holds no branch of its own

The play checks out `origin/<row branch>` detached. Nothing can diverge,
so the reconcile states (fast-forward, switch, `reset --keep`) go, and
the checkout is always a commit `green` names.

### D6. The mirror forwards, the clones push only to it

The `post-receive` hook forwards updated heads and tags to the row's
`forward:` URL in the background. The deploy key it needs is a person's
step; the play installs no credential. The dual `pushurl` in persons'
checkouts is removed by hand (task 8.2).

### D7. Hooks come from `packages/gatehouse/priv/githooks`

`core.hooksPath` names the gatehouse directory; `commit-msg` moves there.
The gatehouse `pre-push` reads the landing's recorded prepush pass for
`main`, which D1 writes on the tree that is pushed. The hook learns to
skip pushes of only claim and id refs.

## Reuse record

- `mix prepush --since` (`verification/FR-1180`) for the landing.
- `git push --atomic --force-with-lease` for the compare-and-swap.
- `lagrange-green-full.timer` (`deployment/FR-295`) as the only trigger.
- `systemd-run` transient units and their restart properties for loop
  liveness, in place of a supervisor in the watch.
- The existing `ops/test/gates/local_play_test.exs` guard for the
  `local_play` tag.
- The runner's `--from` for a loop restarted after exit 75.

## Enforcement

- The landing's `prepush` and the gatehouse `pre-push` hook (recorded pass
  for `main`).
- `ops/test/gates/local_play_test.exs` fails an untagged role converge.
- `LagrangeHost.LocalPlay` refuses on a host with the converged marker.
- The topology suite checks the invariants after every tick.

## Risks

- A push of `main` that bypasses the landing leaves `green` behind until
  the night proves it. Loops start from `green`, so they keep working.
- A defect only Docker or a role converge catches reaches `main` and is
  found the next night. The `local_play` host lane narrows this for role
  changes.
- Deleting the per-push proof before every landing pushes `green` would
  leave `green` behind; task 4.1 lands after tasks 1.1 and 1.2.

## Open Questions

- Priority and approve commits (`coding-loop/FR-055`, `FR-018`) are
  committed on the clone's base; with a detached clone they need a home.
  Options: push them to the mirror's `main` and `green` together, as a
  metadata-only landing (recommended); or push a branch that a landing
  merges.
- Should a landing started on the Mac run its `prepush` on the loop host
  instead? Options: no, one proof on the exact tree is enough
  (recommended); or push a `land/NAME` ref the mirror proves.
- `let-an-agent-rewrite-a-test-under-review` relies on the `rewritten`
  finding (`verification/FR-1044`), which task 6.1 keeps for every change
  but a move; its scenarios now say a move needs no trailer.
