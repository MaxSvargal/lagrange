## Context

The owner asked on 2026-11-05 what in axonn's `apps/axonn/dev/` the
platform should take for RESHER, Reelsberry and later products. The tree
holds 34 files and 7,895 lines of Elixir, plus its tests under
`apps/axonn/test/{mix_tasks,mix/tasks,promoted}` and
`ops/test/mix_tasks`. This change takes the OpenSpec process files. Two
sibling drafts take the rest:

- `ship-the-test-kit-lints-and-run-traces-with-the-engine` takes the
  examples lints, the engine coverage task and the run trace and timeline.
- `move-the-migration-check-and-dev-doubles-to-their-packages` takes the
  migration check, `docs.reads`, the template comment lint, the tier table
  check and the sandboxes double.

Their order is by reuse: this change serves all four repositories, the
second serves the two engine products, and the third is mixed.

## Goals / Non-Goals

**Goals:**

- One verdict per file of axonn's `dev/` (D1), so the move is planned
  per file, not by group.
- Each moved task reads a product's paths from settings and names no
  product.

**Non-Goals:**

- `openspec.ash.verify`. `move-the-ash-contract-verifier-into-the-framework`
  moves it, and `grade-a-products-process-in-gatehouse-openspec` extends it.
- Changing axonn. Its change `move-dev-tooling-to-the-platform` deletes the
  copies after a pin bump.

## Decisions

### D1. Verdict per file

EXTRACT moves the file to a package. ALREADY IN LAGRANGE means a platform
equivalent exists, named with its gaps. PRODUCT-ONLY stays in axonn.
DELETE goes with no replacement needed beyond the one named.

| File under `apps/axonn/dev/` | Lines | Verdict | Reason |
|---|---|---|---|
| `mix_tasks/openspec_check/consumers.ex` | 118 | EXTRACT here | `verification/FR-058` is a platform rule that no Lagrange gate runs; every repo writes platform drafts. |
| `mix_tasks/openspec_check/change_files.ex` | 60 | EXTRACT here | `ChangeShape` checks only directories and `ArchiveBinaries` only archived binaries; nothing checks a stray file in an open change. |
| `mix_tasks/openspec.ash.sync.ex` | 689 | EXTRACT here | Separable from verify; Lagrange's sidecars claim it and RESHER has a copy. |
| `mix_tasks/openspec.evidence.ex` | 368 | EXTRACT here | Generic over `Tree.archived_deltas`; Lagrange's specs already hold its `Evidence:` pointers and one broken one. |
| `mix_tasks/openspec.hygiene.ex` | 268 | EXTRACT here | Anchoring uses `Gatehouse.OpenSpec.IdNext` already; generic. The "Split from" preamble rule is axonn history and is dropped. |
| `mix_tasks/openspec.archive.ready.ex` | 477 | EXTRACT here | Lagrange's roadmap and status do not resolve delta titles against the living spec. The `schema: axonn` branch becomes a setting. |
| `mix_tasks/openspec.scenario.skeleton.ex` | 126 | EXTRACT here | `testing/FR-018` is a platform rule; Lagrange's docs point to axonn's task. |
| `mix_tasks/mutants.check.ex` | 375 | ALREADY IN LAGRANGE | `TaskLedger` with `tick_requires:` judges the diff, so no ceiling is needed. Gaps taken here: note shape and `{no-behavior:}`. |
| `mix_tasks/openspec.check.ex` | 48 | ALREADY IN LAGRANGE | `gatehouse.openspec.check` over `Gatehouse.OpenSpec.checks/0`. Its `--write-tier-table` goes with the tier table check. |
| `mix_tasks/openspec.next.ex` | 318 | DELETE | `gatehouse.openspec.roadmap`, `Gatehouse.OpenSpec.Status` and the coding loop replace it; only pawl's `.loop` calls it. |
| `mix_tasks/verify.change.ex` | 567 | DELETE | `gatehouse.quarantine`, `test.affected` and `LagrangeTestKit.ScenarioReport` replace it; only pawl's `.loop` and a hook call it. Its baseline subtraction of a red base is out of scope by `revert-a-red-base-and-stop-on-cost`. |
| `mix_tasks/openspec.ash.verify.ex` | 1,661 | EXTRACT elsewhere | `move-the-ash-contract-verifier-into-the-framework`. |
| `mix_tasks/openspec_check/debugging_doc.ex` | 108 | PRODUCT-ONLY | Checks axonn's `docs/agents/debugging.md` against axonn's run event kinds and sweep worker. One consumer. |
| `mix_tasks/openspec_check/tier_table.ex` | 255 | EXTRACT, third draft | `testing/FR-031/S4`; the registry is `LagrangeTestKit.Tiers`. |
| `mix_tasks/docs.reads.ex` | 310 | EXTRACT, third draft | Transcript reads of any repo's agent docs; generic. |
| `mix_tasks/migrations.check.ex` | 134 | EXTRACT, third draft | `deployment/FR-072`; every product ships migrations. |
| `mix_tasks/lint.template_comments.ex` | 126 | EXTRACT, third draft | Guards `lagrange_gen`'s `priv/base`, which the platform owns. |
| `fakes/hosting/sandboxes/fake.ex` | 67 | EXTRACT, third draft | Implements the platform behaviour `Lagrange.Hosting.Sandboxes`, including its test-only callback. |
| `test_kit/mix_tasks/lint.examples.ex` | 106 | EXTRACT, second draft | Wraps `Lagrange.Examples.Lint`, which `surface.baseline` marks dead without it. |
| `test_kit/mix_tasks/lint.tautology.ex` | 47 | EXTRACT, second draft | Wraps `Lagrange.Examples.Tautology`. |
| `test_kit/mix_tasks/lint.max_runs.ex` | 56 | EXTRACT, second draft | Wraps `Lagrange.Examples.RunsLint`. |
| `test_kit/mix_tasks/lint.untested_actions.ex` | 160 | EXTRACT, second draft | `testing/FR-077`; generic Ash introspection. |
| `test_kit/mix/engine.test.coverage.ex` | 36 | EXTRACT, second draft | Drives `Lagrange.Engine.Test.CoverageFormatter`; it sets `AXONN_ENGINE_TEST_COVERAGE`, which the formatter no longer reads, so `--pipeline` is ignored today. |
| `mix_tasks/axonn.run.trace.ex` | 169 | EXTRACT, second draft | Reads only engine tables. |
| `mix_tasks/axonn.run.timeline.ex` | 182 | EXTRACT, second draft (engine part) | Engine spans move; design spans stay in axonn through a callback. |
| `mix_tasks/axonn.run.inspect.ex` | 51 | PRODUCT-ONLY | Wraps `Axonn.Build.RunReport`. |
| `mix_tasks/axonn.design.eval.ex` | 290 | PRODUCT-ONLY | The designer's A/B evaluation. |
| `mix_tasks/design_eval/judge.ex` | 298 | PRODUCT-ONLY | Its blind pairwise judge is generic in shape, with one consumer: incubating. |
| `mix_tasks/design_eval/lane.ex` | 408 | PRODUCT-ONLY | Runs axonn's design lanes. |
| `mix_tasks/design_eval/report.ex` | 293 | PRODUCT-ONLY | Prints the evaluation. |
| `mix_tasks/design_eval/suite.ex` | 196 | PRODUCT-ONLY | Axonn's briefs. |
| `fakes/design/port/fake.ex` | 884 | PRODUCT-ONLY | Implements `Axonn.Design.Port`. |
| `fakes/studio/conversation/reader/fake.ex` | 94 | PRODUCT-ONLY | Implements an axonn behaviour; its `$callers` pattern is already `Lagrange.Fake`'s. |
| `recorders/capture_fixture_test.exs` | 25 | PRODUCT-ONLY | Records axonn's capture fixture (`testing/FR-044`). |

Reuse, weighed per consumer:

| Item | Lagrange | axonn | Reelsberry | RESHER |
|---|---|---|---|---|
| consumers, change files, evidence, hygiene, archive ready, skeleton | runs them | runs them | gains them | gains them on adoption |
| `ash_sync` | its sidecars | runs it | no Ash contract yet | has its own copy |
| examples lints | tests its packages | runs them | when it writes `examples` | no |
| `untested_actions` | no product domains | runs it | Ash domains | Ash domains |
| run trace and timeline | no | runs them | engine runs | no engine |
| migration check | its packages' migrations | runs it | 6 migrations | Postgres migrations |
| `docs.reads` | its agent docs | runs it | its docs | its docs |

### D2. Corrections to `keep-one-copy-of-the-tooling` D2

That table sends every `dev/` task to `gatehouse` or `gatehouse_openspec`.
Four rows change:

- `openspec.next`, `verify.change` and `mutants.check` do not move. Moving
  them would ship a second loop and a second ledger beside the platform's.
- The `lint.{examples,tautology,max_runs}` wrappers need
  `Lagrange.Examples`, which lives in `lagrange_engine`; `gatehouse` is the
  dependency-light library and cannot depend on it. They go to
  `lagrange_engine`; `lint.untested_actions` needs only Ash and goes to
  `lagrange_test_kit`.
- `migrations.check` needs `Lagrange.Hosting.Publish.MigrationClassifier`,
  and no product but axonn builds `lagrange_hosting`. The third draft moves
  the classifier to `lagrange_kernel`.
- Moved tasks take their package's prefix (`gatehouse.openspec.*`,
  `lagrange.engine.*`), as every package task already does, rather than
  keeping bare names. A product keeps a bare name as a root alias where its
  CI or docs call it, as axonn already does for `openspec.ids.check`.

A lane running `keep-one-copy-of-the-tooling` task 2.1 or 2.2 takes these
verdicts for the files above.

### D3. Generalization

| Coupling in axonn's copy | Becomes |
|---|---|
| `@root Path.expand("../../../../..", __DIR__)` in consumers and the skeleton | `Gatehouse.Config.root()` and `settings[:root]` |
| A consumer's path checked only against the repo root | also against `openspec: [consumer_roots:]`; a root missing from disk reports the path as unchecked |
| The allowed change files, inline | `openspec: [change_files: [extensions:, dirs:, names:]]`, defaulting to axonn's set plus `proposed` and `scr` |
| `Lagrange.Config.ash_domains(:axonn)` | the domains of every OTP app in the project, read from each app's `ash_domains` env |
| `@capabilities %{Lagrange.Engine => "agents", ...}` | `openspec: [ash_sync: [capabilities: %{}]]`, else the domain's last segment in kebab case |
| `openspec/undescribed-actions.ceiling` | `ash_sync: [ceiling:]`; without it the count is printed, not held |
| `schema: axonn` special case in archive ready | the schema's own `tasks` artifact; no schema name in code |
| `--verify` running `openspec.ash.verify` | `archive_ready: [verify: "<task>"]` |
| `openspec/unrecorded-faults.ceiling` | none: the ledger judges only ticks the diff makes |

### D4. Why the sync is separable from the verifier

`openspec.ash.sync.ex` does not reference `Mix.Tasks.Openspec.Ash.Verify`,
and the verifier does not call the sync. They meet at the file: the sync
writes `openspec/specs/<cap>/contract.md` between `ash-derived` fences, and
`verification/FR-992` (in `grade-a-products-process-in-gatehouse-openspec`)
reads those sidecars as a baseline. This change keeps the fence format and
the file path byte for byte, so either may land first.

### D5. The ledger, not a second fault task

`mutants.check` counts ticked tasks without a record against a ceiling
file because 390 tasks were ticked before the rule. `TaskLedger` reads
only ticks the diff makes, so old ticks are not debt and no ceiling is
needed. Its two missing rules join it: a required note must read
`<path>[:line] -- <what>` with a path that exists (RESHER's
`mutants.records` checks the same), and `{no-behavior: <reason>}` on the
task stands in for the notes. The recogniser's self-test in
`mutants.check` becomes ordinary unit tests.

## Risks / Trade-offs

- `verification/spec.md` is 104,112 bytes against a 105,000 row; six
  requirements add about 5,000. The archive raises the row with a reason,
  as `pay-down-the-ratchet-rows` allows; the
  `split-the-gates-out-of-the-testing-capability` draft is the longer
  answer.
- The ids `verification/FR-1069` to `FR-1074` came from
  `mix gatehouse.openspec.id_next` on this branch. A lane that takes ids in
  parallel may collide; `gatehouse.openspec.ids` finds it at merge.
- Regenerating Lagrange's sidecars writes under `openspec/specs/`. A person
  commits the first `--write`; after that `--check` only reads.
- The consumers check can fail Lagrange drafts that predate it. Task 1.2
  runs it over the open drafts before it joins the gate list.
