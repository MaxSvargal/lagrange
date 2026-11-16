## Why

Five defects surfaced at the 2026-11-12 land. Four are false reds or
holes in existing steps; the fifth asks for a rule an approved
requirement forbids, so it is recorded here and left to the person.

- `loop.rehearsal` at `precommit` on a land branch whose HEAD only
  merges lane branches read `Change:` trailers with `--first-parent`,
  so the trailers of the merged lane commits were invisible and the
  step failed with "names no change" although `prepush` passed.
- `mix gatehouse.openspec.task_commit` wrote the subject
  "Write `coding-loop/FR-280/S1` first in": a dangling preposition, and
  a cut that could split a backticked span or keep a `{key: value}`
  marker.
- The `:local_play` tests of `lagrange_hosting` and
  `lagrange_model_access` sat in no tier lane: their suites exclude the
  tag and `ops/tiers.exs` gave the tier a lane for `lagrange_host` only,
  so they never ran.
- `allocation_always_yields_a_label_test` failed with `--seed 605095`:
  `Slug.slugify/2` keeps control characters, so the name "\b" asked for
  the label "\b".
- `openspec.status.check` under `GATEHOUSE_ACTOR=agent` names a change
  the orchestrator approved on the lane branch. `verification/FR-1177`
  forbids exempting a status by its commit's trailers, so no fix is made
  here.

## What Changes

- `Ops.LoopRehearsal` reads the `Change:` trailers of every commit in
  `fork..HEAD`, merged lane commits included, when the working diff
  names no change. A branch whose commits carry no trailer still fails.
- `Gatehouse.OpenSpec.TaskCommit` drops `{key: value}` markers, counts a
  backticked span as one word, ignores a period inside one, and never
  ends the subject on an article, preposition or conjunction. The
  50-character cut of `coding-loop/FR-237` stays.
- The `local_play` tier gets lanes for `lagrange_hosting` and
  `lagrange_model_access`, keyed over their own `priv/**` and
  `lagrange_host`'s.
- `Lagrange.Hosting.Routing.Label.from_project_name/1` passes the slug
  through `Lagrange.Slug.hyphenate/1`, so a label holds only
  `[a-z0-9-]`.
- No new gate step.

## Non-Goals

- Trusting an `Approved-By:` trailer on a lane branch
  (`verification/FR-1177`).
- Raising the subject limit above 50 characters.

## Impact

- `ops/lib/loop_rehearsal.ex`, `ops/tiers.exs`, `docs/agents/testing.md`
  and their tests.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`.
- `packages/lagrange_hosting/lib/lagrange/hosting/routing/label.ex`.
- Apps: ops, gatehouse_openspec, lagrange_hosting.

## Open question

The orchestrator approving a change on a lane branch is refused at the
agent's `precommit` by design. Options: approve on `main` before
`mix gatehouse.lane.new` (no code change; recommended), or a spec
change request to `verification/FR-1177` naming a record an agent
cannot write.
