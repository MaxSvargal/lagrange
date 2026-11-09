## Context

See proposal.md, "Why". The workspace packages share the root `deps/`
and `mix.lock`; `examples/gatehouse_phoenix` has its own lock.

## Decisions

- **New requirement, not a delta.** `FR-251` is not archived, so a
  MODIFIED delta has nothing to modify.
- **Compare heads, not lock contents.** `Ops.Land` records `HEAD`
  before a merge and lists changed paths named `mix.lock` after it, so a
  merge that leaves locks alone costs one `git diff`.
- **Every changed lock's directory.** The same code covers the root and
  the example lock; no list of locks to keep.
- **Reuse.** The `git` and gate helpers of `Ops.Land`; no new module.

## Risks / Trade-offs

- A rerun after a failed `mix deps.get` sees no lock change; the fix
  line tells the person to run it by hand first.
