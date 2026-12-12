## Context

The proposal's evidence: the play detached loop checkouts, the watch moved the base under them with `update-ref`, and `hold` committed in a loop owner's checkout.

## Decisions

### D1. On the row's branch with `checkout -B`

`git checkout -B BRANCH --track origin/BRANCH` covers a detached `HEAD`, another branch, a missing local row branch and a row branch behind or diverged by patch in one command. The guard before it, `git cherry` of the mirror's branch against the local row branch, keeps a branch holding a commit the mirror lacks by patch. Another local branch is left as it is, so switching away from it loses nothing.

### D2. The collector reads the rows' branches from the health unit

The collector runs as root and knows only accounts. The unit passes `NAME=BRANCH` per row; a checkout whose name no row gives gets only the `ahead` check.

### D3. The watch marks its root in the checkout's git config

The commit commands already run git in the invoking checkout, so the mark is read where it applies. The watch sets it when it starts its ticks; a running watch is marked at its next restart.

## Forward review

### Related changes

- `stabilize-the-loop-and-main-gate` (draft): its `deployment/FR-253` delta and design D5 detach the clone; this change supersedes them, and that change drops them before it is archived.
- `keep-an-approval-made-on-a-loop-host` (`deployment/FR-523`, `coding-loop/FR-730`): the `refs/kept/` save stays; `approve` in a watch's root is now refused before FR-730's publish path.
- `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror` (`coding-loop/FR-595`): the watch's item for the owner's workstation base; this change reads loop owners' checkouts from the host.
- `keep-the-git-environment-out-of-tests` (`deployment/FR-2625`): the same collector-file and health-pass pattern.

### Options

Two-way door: the play step, the collector function, the finding module and the refusal each revert alone. The other option for item 1, the FR-253 fast-forward and switch steps as separate cases, is more script for the same end state.

### Load and time budget

Per converge, one `git cherry` per checkout. Per collector run, two read-only git calls per `~/loops/*` checkout. One `git config` read per commit command.

### Complexity

One shell branch in `repo.yml`, one collector function, one 50-line finding module, two `Watch` functions and three call sites.

### Resource bounds

The collector writes one line at most per state per checkout; the alerts are one per checkout and state.

### Recursion and re-entry

A second converge finds the checkout on its branch at the mirror and exits without a change; a second collector run rewrites its file whole.

### Failure and degraded mode

A failed checkout is a `warning:` and the play goes on. A git call the collector cannot make writes no line. An unreadable mark refuses the commit (fail closed).

### Security and tenancy

The collector reads with `safe.directory='*'` and writes nothing in a checkout. The mark is in the checkout's own git config, written by its owner's watch.

### Public interface

The git config key `lagrange.watchRoot`, the collector file `checkout-ACCOUNT.txt`, the unit variable `LAGRANGE_LOOP_BRANCHES` and the `checkout:` alert keys.

### Observability

The `checkout:off:PATH` and `checkout:ahead:PATH` alerts of the health pass, the play's `warning:` lines, and the refusal message naming the work checkout.

### Second and third step

Let `hold` and `approve` commit in a temporary worktree and push to the mirror, as `priority` does, so a person on the host need not switch checkouts.
