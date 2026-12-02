## Context

`priv/githooks/pre-commit` formats the staged files, then, for an actor
only, runs `mix gatehouse.run precommit --tree <tree>` and refuses on a
red or unjudged end.

## Decisions

- D1. The actor case is dropped from the gate's entry condition; the
  `GATEHOUSE_IN_HOOK` guard and the `mix.exs` plus `.gatehouse.exs` guard
  stay, so a nested commit and a repository without the gate run nothing.
- D2. A red verdict refuses a person's commit with the same lines as an
  actor's. `git commit --no-verify` stays the person's own way past it.
- D3. An unjudged end (exit 75, 124, above 128, or exit 0 with no green
  verdict) refuses an actor's commit as before and passes a person's with
  a warning naming the cause and the log. Rationale: the product rule; a
  fault of the machine is recorded and judged again at the push.

## Risks

- A person's first commit on a cold build compiles; later commits reuse
  the build and the step keys of `testing/FR-1343`.
