## Context

`MaterializedApp.start_script` runs `Schema.prewarm_command()`, then
`mix deps.get` through `MixCommand`, then `mix phx.server`. The prewarm
step ran `cp -an` over `deps` and `_build`, which keeps each file the
workspace holds and fills in each file it lacks. See proposal.md, Why.

Mix 1.20 decides a dependency is stale from its
`.mix/compile.elixir_scm`, which records the lock entry it was compiled
from. A missing manifest marks the dependency for compile. A manifest
that matches the lock sends Mix on to compare the requirement with the
built `.app` version, and a mismatch there is an error, not a rebuild.
`mix deps.get` deletes the manifest of each dependency it fetches.

## Goals / Non-Goals

**Goals:** a start rebuilds any dependency whose lock entry moved, and a
workspace an older start broke heals without an operator.

**Non-Goals:** see proposal.md, Non-Goals.

## Decisions

- **Whole directories, copied where the workspace has none.** A
  dependency's source, manifest and `ebin` are one fact. Copying through a
  temporary name and `mv` keeps an interrupted copy from passing as a
  complete one. Alternative: keep `cp -an` and delete the prebuilt
  manifest after it. Rejected: it throws away the prebuilt compile for
  every fresh workspace.
- **Heal by comparing manifest and version with the prebuilt set.** A
  manifest byte-identical to the prebuilt one beside a `.app` whose
  version differs can only come from the old merge. Deleting that
  manifest gives Mix the missing-manifest case it rebuilds from.
  Alternative: delete every build whose version differs from the lock.
  Rejected: the shell would have to parse `mix.lock`.
- **Enforcement:** `sandbox/FR-302/S1` and `S2` in
  `packages/lagrange_hosting/test/lagrange/hosting/prewarm_rebuild_test.exs`,
  which build a real mix project against a git dependency at two tags.
  A fault-injection record is under tasks.md.

## Reuse record

- `MixCommand.command/1`: saves and restores manifests when the lock and
  vendor inputs are unchanged. It does not decide what the prewarm copies,
  so it stays as it is.
- `Publish.Phases.from_development`: merges the development build into a
  candidate with the same `cp -an`. `Candidate.seed/4` copies the serving
  slot's `_build` whole first, and those builds carry their own
  manifests, so the merge does not put a foreign manifest beside an
  `ebin` there. Kept as it is, and named under Risks.

## Risks / Trade-offs

- [A workspace holds a dependency directory the prebuilt set also has,
  with stale contents] → Mix judges it from its own manifest, as it does
  without a prebuilt set.
- [The `vsn` grep reads `ebin/<app>.app` by the build directory's name]
  → a dependency whose app name differs from its directory is never
  healed, and rebuilds only as Mix decides.
- [A candidate slot whose dependency build lost its manifest before the
  development merge] → the merge can pair the development manifest with
  the slot's `ebin` the same way. No path known today leaves a seeded
  slot in that state.
