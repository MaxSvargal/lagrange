## Context

Review `~/manual/review-1219/landing.md` (2026-12-19), sections 0 to 5: eight routes onto `main`, four static sets, no base-red rule on any in-code route, and records lost on dequeue, follow and lock takeover.

## Decisions

- The check lives in `gatehouse` (`Gatehouse.Landing`), the one package every lander depends on; `lagrange_loop` and `gatehouse_openspec` call it, no new seam.
- Same finding = step, file and text with its numbers dropped, so a line shift does not make a base red new; a finding with no file matches only the same text.
- The base's findings come from the same check on the base commit, in a kept detached checkout (incremental compile), cached per base sha under the common git directory, and are read only when the branch is red.
- A failed queue entry stays queued but skipped, so the train and the owner still see and settle it, and the entries behind it land.
- The lock's stale takeover uses a guard file rather than `flock`, which Elixir's `File` does not offer.

## Forward review

### Related changes

`land-past-reds-the-base-already-has` (`coding-loop/FR-10312`, `coding-loop/FR-10313`) applies the base-red rule to the finish gate and the landing grade of the runner; this change applies it to the static landing check on every route, which `coding-loop/FR-10312` does not see. `never-hold-development-on-anything-but-precommit` (`coding-loop/FR-10026`) and `replace-prepush-with-an-async-mix-check` own the queue's prepush.

### Options

Two-way door: each route's call is one line and can be reverted alone. Rejected: subtracting the `MainStatic` verdict (its log tail has no files); running the base only from the tick (a landing could not wait for it).

### Load and time budget

A green landing adds nothing over the static steps it ran before. A red one adds one static run on the base per base commit, incremental in the kept checkout.

### Complexity

One new module of about 120 lines; each route changes by a few lines.

### Resource bounds

The base cache holds one small JSON file per base commit judged red; the kept checkout is one tree. The queue reads the last 500 outcomes per drain step, as `status/1` does.

### Recursion and re-entry

`Lock.take/1` retries at most three times; the guard's own staleness ages out after five seconds.

### Failure and degraded mode

A base checkout that cannot run makes its findings differ, so the branch's red refuses as before: the failure is safe, never a wrong landing.

### Security and tenancy

No new input crosses a trust boundary; the check runs the repository's own steps in its own checkout.

### Public interface

`Gatehouse.Landing.checks/2`, `findings/2` and `refusing/2`; `Gatehouse.OpenSpec.Land.Steps.landing/2`.

### Observability

A refusal names each finding with its file and line in the outcome; a dequeued failed entry and a diverged base each open an inbox item.

### Second and third step

`mix gatehouse.landing.check` for `trainq hotfix`, `lgtrain.sh` and `mix lagrange.ship`, emptying the scan test's exceptions; the converged-ledger watch step (review I2).
