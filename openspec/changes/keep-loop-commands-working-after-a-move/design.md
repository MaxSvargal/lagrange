## Evidence

- From the orchestrator's brief of 2026-12-24: a loop command ends with "the dependency build is outdated, please run mix deps.compile" for up to 15 minutes after a landing that changes `mix.lock`, or waits on the build lock.
- `coding-loop/FR-741` and `FR-742` build the next lock beside the running watch and start units past Mix's check. A person's command goes through the host's `mix`, whose run on a check host seat already skips the check (`FR-2130`); its run on the host itself does not.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: `land_follow` is skipped while the base waits for its build; `code_follow`, the next step to move the checkout, was not.

## Decisions

- `lagrange-mix` compares the two stamps the watch keeps, `_build/.lagrange-commit` and `deps/.lagrange-lock`, with the checkout. Only `lagrange.loop` goes past the check: a test or compile on an old build would mislead.
- `code_follow` waits on the same condition as `land_follow`; the tick after the build is made moves the checkout.

## Forward review

### Related changes

`keep-the-loop-checkout-ready-before-a-command-runs` left a person's command between a move and the next tick out of scope; this closes it.

### Options

Two-way door: a revert removes it. Building inside the landing would hold the landing for the build and race the watch's own. Leaving the landing's local move to the watch would let a later landing start from the old base and push over landed work.

### Load and time budget

One `git rev-parse` and one checksum per loop command on the host.

### Complexity

One shell function and one condition.

### Resource bounds

None used.

### Recursion and re-entry

None.

### Failure and degraded mode

A build with no stamp keeps Mix's check. A command that needs code only the new build has fails by its own name, and works once the build is made.

### Security and tenancy

Nothing changed.

### Public interface

None.

### Observability

As before.

### Second and third step

A person who runs Mix itself, past the host's `mix`, still meets its check.
