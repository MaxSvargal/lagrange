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

`StartApplication`, after a wake, and `RestartApplication`, after
`CheckApplications` finds a running sandbox that does not answer, both
start the application through `ApplicationLiveness.start_from/2` and hold
in `hold/1` until it answers, its compile fails, or the hold ends. Neither
changed the record, and `RestartApplication` recorded a hold that ended as
`:timeout`, a host cause.

## Goals / Non-Goals

**Goals:** a start rebuilds any dependency whose lock entry moved, and a
workspace an older start broke heals without an operator. An application
that cannot serve leaves its sandbox `failed` with a reason someone can
read, and stops being restarted.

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
- **The transition in `hold/1`.** Both start paths end there, and it is
  the one place that sees the outcome. The record is read again before
  the write, so a sandbox someone stopped during the hold stays stopped.
- **An exited process is read from `MaterializedApp.probe/1`.** It
  answers `:start` once nothing runs, which is the same reading the
  restart acts on. A compile failure in a server that still runs keeps
  its old outcome: that is the owner's preview, read through
  `build_state/1` (`studio/FR-008`).
- **`:resource_cap` for the cause.** The set is closed in `ash_sandbox`,
  `ColdStartWorker` already records it for a sandbox that declines for
  the tenant's reasons, and it is outside `ColdStartWorker.host_causes/0`,
  so nothing relaunches the sandbox. Alternative: a new `:application`
  cause. Rejected: it changes the library's closed set for one caller.
- **The fold in the gateway's report, for non-host causes only.** Axonn's
  plug reads `state` first, and `:running` sends it to the missing-route
  answer. A host-cause record whose compute runs keeps its old report.
- **The deadline stays in Lagrange.** `hold_ms` already bounds the hold,
  and the plug only reads the record. Nothing in Axonn needs a timer.
- **Enforcement:** `sandbox/FR-302/S1` and `S2` in
  `packages/lagrange_hosting/test/lagrange/hosting/prewarm_rebuild_test.exs`,
  which build a real mix project against a git dependency at two tags.
  `sandbox/FR-303/S1` to `S4` in
  `packages/lagrange_hosting/test/lagrange/hosting/application_failure_test.exs`,
  which run the start workers against `Lagrange.Hosting.Test.Mechanism`.
  Fault-injection records are under tasks.md.

## Reuse record

- `MixCommand.command/1`: saves and restores manifests when the lock and
  vendor inputs are unchanged. It does not decide what the prewarm copies,
  so it stays as it is.
- `Publish.Phases.from_development`: merges the development build into a
  candidate with the same `cp -an`. `Candidate.seed/4` copies the serving
  slot's `_build` whole first, and those builds carry their own
  manifests, so the merge does not put a foreign manifest beside an
  `ebin` there. Kept as it is, and named under Risks.
- `SandboxRecord`'s `:mark_failed`: takes the cause and the detail, so the
  transition is one update.
- `Script.tail/2`: bounds the detail to whole characters.
- `OutageNotice` and `OperationLog`: `RestartApplication` keeps writing
  both, so the operator's notice and the site's facts are unchanged.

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
- [A host fault on the path the edge dials reads as an application that
  does not answer] → the record settles for the tenant. Its detail holds
  the log, which shows a server that booted, and an owner action moves it
  back to `running`.
- [An owner action through `execute_in_sandbox/3` repairs] → `adopt/1`
  marks a `failed` record whose compute runs as `running` again, and the
  next check restarts the application once. That is the way back, and it
  takes a person's act.
- [Compute stays up for a settled record] → the idle sweep stops only
  `running` records, so it holds its memory until an owner acts.
