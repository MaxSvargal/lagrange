## Context

A loop runs from its checkout's working tree. The checkout moves at a
converge (`deployment/FR-253`), and the unit restarts when the converge
moved it (`deployment/FR-284`, approved, 0 of 2 tasks ticked; the role's
start is `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:354`,
`daemon-reload` and `enable --now`). The watch fetches its base each tick
(`packages/lagrange_loop/lib/lagrange/loop/git.ex:73`, `coding-loop/FR-268`)
and runs after-landing commands when the base head changes
(`packages/lagrange_loop/lib/lagrange/loop/after_landing.ex:3`). The
status report starts at
`packages/lagrange_loop/lib/lagrange/loop/status.ex:31`.

## Evidence

MEASURED 2026-11-26 on 130.17.17.61 as dev1, read only:

- `git -C ~/loops/lagrange log -1 --format='%h %ci'`: `526adf831
  2026-11-24 05:35:00 +0300`.
- `git -C ~/loops/lagrange rev-list --count 526adf831..origin/main`: 399.
- `~/loops/resher` at `25ffca45`, 2026-11-24 10:35:19 +0700.
- 19 entries in the train bridge's `queue/` at 14:20Z (`sudo -n -u dev2
  ls /home/dev2/orch/trainq/queue | wc -l`); the brief counts 18.

From the brief of this lane: 128 open orchestrator plan items, merge waves
`mergewave2` to `mergewave5` for loop fixes, changes paused since
2026-11-25.

## Decisions

### D1 Follow after a landing that touches loop code, between turns

`Lagrange.Loop.CodeFollow` runs in the watch tick after the base fetch.
It reads the land log's landed commits since the checkout's head, and
when one touches `code_paths:` and the followed branch holds it, it waits
for no live turn in the loop's units (the units module), then runs `git
merge --ff-only` on the clean checkout, the compile of `mix lagrange.loop
setup`, and `systemctl --user daemon-reload` and `restart` of the units
from `systemd-run --user`, so the watch's own restart does not kill the
step. One `code_follow` event records the old and new head, seconds and
the result. Alternative: restart from the after-landing commands of
`coding-loop/FR-684`. Rejected: they run in the checkout without knowing
turns or units.

### D2 Never move a checkout that holds work

A dirty working tree or a checkout whose head is not an ancestor of the
followed branch is left as it is; one item `code-follow:PATH` names the
state, the commits ahead and the next step.

### D3 Lag is a line and a figure

The status prints `checkout: N commits, H h behind BRANCH (M of loop
code)` per loop checkout, H from the commit time of the oldest commit
the checkout lacks. The daily metrics add `checkout_lag_commits` and
`checkout_lag_hours`; a lag of loop code older than 6 hours opens one item
`checkout-lag:PATH`, closed when the lag is 0.

## Risks / Trade-offs

- A landing that breaks the loop's compile leaves the loop on its old
  code with an item; the restart happens only after a successful compile.
- A long turn delays the move; the lag line shows it.
