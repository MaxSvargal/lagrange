## Context

The forward is POSIX `sh` in a bare repository's `post-receive`, rendered per row by the `loop_host` role. It runs in
the background once per forward target for every push. A forward target's `pre-receive` is
`lagrange-msgcheck-pre-receive`: first the forward guard (`deployment/FR-2043`, `deployment/FR-2047`), then the
message check (`deployment/FR-604`).

## Decisions

D1. One source of truth: the mirror a push first reaches judges it. A push whose `lagrange-forward` option names a
host the target file lists ends the hook with exit 0 right after the guard admits it. The option was already the
target's only trust in its forwarder (`deployment/FR-2043`). Anyone who could forge it could already write refs
there, so skipping the check on it gives nothing new away. A mirror with no target file never skips: the option
alone is not trust. The 130 stopgap (`forwarded=1`, exit before the check) is this rule, now delivered by the role.

D2. The message check of a direct push keeps following the product's text setting, as `deployment/FR-604` already
says: the pushed tip's `text: [cyrillic: :allow]` lifts it. The owner's 2026-12-10 lift for RESHER is
`verification/FR-1041`'s setting, which the primary's check honours. No second reader of the product's settings is
added. A target never judges a forwarded push, so its own copy of the setting cannot disagree with the primary's.
130's refusals of RESHER main after the lift show that its hook was older than the tip reading or did not match the
setting. The 130 converge brings it to the current hook; with D1 it no longer matters for forwards.

D3. Coalesce instead of fan out. `flock -n 9` on `forward-lock-ID`, opened by the forward's subshell, with ID the
`cksum` of the URL so that each target of one mirror has its own lock. Every invocation first appends its push's
deletions (`:REF` lines) to `forward-pending-ID`, then loops: while the mark exists and the lock is taken, it renames
the mark away, keeps each deletion whose ref is still gone, and pushes; it unlocks and checks the mark again. A push
that loses the race leaves only the mark. The holder sees the mark before or after its unlock, so no push is left
behind (an unlock then a late mark: the outer loop takes the lock again). Each pass pushes the mirror's current refs,
so N pushes during one forward cost one more push, not N.

D4. Fail fast. `timeout -k 10 LIMIT` wraps each `git push` and the `git ls-remote` of a refused fast-forward, and
exits 124, or 137 after the kill, which counts as 124. A timeout of the forced push skips the fast-forward push. Both
fast-forward refs are then written to `forward.state` as `refused: timeout`, and the log line ends `timed out after
LIMIT s`. `timeout` signals its own process group, so a local or ssh transport and its children end together.

D5. An alert instead of a silent retry. The forward keeps only `forward-refused-ID`: `COUNT SINCE URL`, where SINCE is
the Unix time of the streak's first refusal. A forward that lands removes it. The health collector already runs as
root before each health pass and writes the files the pass turns into alerts (`deployment/FR-1616`). It adds one step,
`forwards`, over `$LAGRANGE_MIRROR_ROOT/*.git/forward-refused-*`, and writes the targets past either bound to
`forward-host.txt`. `Lagrange.Loop.HealthPass.Units` turns each line into a person alert. Closing the alert is the
pass's existing resolve when the finding goes (`coding-loop/FR-1617`). The bounds are role variables rendered into the
health unit, as `checkhost_refusals` is.

D6. Remove, do not toggle: no switch keeps the old fan-out or the old re-judging.

## Risks

- A forward whose target hangs for the whole timeout holds the lock for LIMIT s. Pushes during that time leave one
  mark, which costs one more push at the end.
- A deletion and a re-creation of one ref in a single coalesced run: the deletion is dropped because the ref exists
  again, and the forced head push carries the new one.

## Forward review

### Related changes

- Narrows `refuse-cyrillic-in-commit-messages-on-every-landing-path` and
  `let-a-mirror-follow-the-products-cyrillic-choice` (`deployment/FR-604`) for forwarded pushes.
- Builds on `declare-the-git-primary-and-guard-its-forward-targets` (`deployment/FR-2043`, `deployment/FR-2047`),
  `forward-main-to-the-public-repository-by-fast-forward-only` (`deployment/FR-1935`) and
  `bound-the-mirror-forward-log` (`deployment/FR-2021`): the log line, `forward.state` and `forward-diverged` keep
  their formats.

### Options

Two-way door: restoring the three hook files from git brings the previous behaviour back.

### Load and time budget

At most one forward process chain per mirror and target. One push to a refusing target costs at most two `git push`
calls and LIMIT s each.

### Complexity

O(1) forwards per target at a time; the collector step is O(mirrors × targets).

### Resource bounds

One lock, one mark and one streak file per mirror and target, each a single line or a list of deleted refs.

### Recursion and re-entry

Re-entry is the point: a forward that finds the lock held only writes the mark.

### Failure and degraded mode

A missing `flock` or `timeout` would fail the forward: both are util-linux and coreutils, present on every host the
role converges. A failed rename of the mark ends the run, and the next push drains it.

### Security and tenancy

Unchanged trust: the forward guard's option decides, as `deployment/FR-2043` does today.

### Public interface

New role variables `lagrange_forward_timeout_s`, `lagrange_health_forward_refusals`,
`lagrange_health_forward_behind_s`; new alert key `forward:refused:REPO:URL`.

### Observability

`forward.log` keeps one line per push; `forward.state` names a timeout; the alert names the mirror, the target, the
count and the first refusal.

### Second and third step

The collector could name the newest refusal line of `forward.log` in the alert; the act points at the log for now.
