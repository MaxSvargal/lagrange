## Context

See proposal.md, "Why". The landing tree is a worktree like a lane's, so
it starts the same way: from the invoking checkout's `deps/` and `_build/`
by copy-on-write clone, then the once-per-lock preparation of
`testing/FR-1003`.

## Decisions

- **Clone the whole `_build`, as `testing/FR-1109` does.** A fresh
  checkout's `mix.exs` files are newer than the cloned manifests, so Mix
  recompiles the workspace and its path packages in the new tree, which
  keeps `__DIR__`-derived paths such as `Ops.Lanes`' root pointing at the
  new tree. Hex dependency builds are reused while the lock's entry
  matches their manifest; one the source was still compiling has a stale
  `compile.elixir_scm` or no `.app`, and Mix compiles it again.
  Alternative: `Ops.Lanes.seed_builds/2`, which reads only packages'
  `_build/test` and not the workspace's root build; it would need the
  main checkout's root as another source for no measured gain.
- **Reuse the tree on a second run.** The first failing step names its
  fix in the tree; running the command again merges nothing new (`git
  merge` of a merged branch is a no-op) and continues with the gates.
- **Print, never push.** `mix gatehouse.push` and the pre-push hook stay
  the caller's; the printed command carries the ssh keepalives
  `docs/agents/gates.md` asks for.

## Reuse record

- `Gatehouse.OpenSpec.LaneNew` / `mix gatehouse.lane.new`: adopted for
  the tree; gains `:branch`.
- `Ops.Lanes.seed_builds/2` and `seed_template/2`: not adopted, see above;
  the gates keep calling them for packages' test builds.
- `mix gatehouse.handback` (`testing/FR-1034`): trial merge of one lane
  with its base; not a landing of several branches onto `origin/main`.
- `mix gatehouse.push` (`verification/FR-1166`): the push; deliberately
  not called.
- `land-every-lane-through-one-queue` (draft, `mix gatehouse.land`): the
  queued lander that will supersede this command; not built yet.

## Risks / Trade-offs

- A cloned `_build` doubles nothing on APFS until a file changes; on a
  disk without clones it is a full copy. → `mix gatehouse.disk` already
  guards the heavy runs.
- A hex dependency recompiled in the source at the instant of the clone
  could keep a stale `.app` with fresh manifests. → Mix's lock check
  catches a lock change; a manual `mix deps.compile DEP` repairs the rest.
