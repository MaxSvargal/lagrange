# Measurements

The runs and incidents behind the rules in the other pages, kept apart so a
reader who wants the rule reads the rule first. Each names the section it backs.

## From [`testing.md`](testing.md)

The runs and incidents behind the rules above, kept apart so that a reader who
wants the rule reads the rule first. Each names the section it backs.

### Both apps side by side ("Pick the run, not the suite")

MEASURED 2026-09-17: 4036/4036 (294s) and 1682/1682 (354s) side by side, about six minutes against eleven serial. `mix prepush` does this for you as of 2026-09-18 -- its suite step is `test_side_by_side/1` in the umbrella `mix.exs`, one `mix test` per lane (the lanes are `side_by_side_lanes/1`), each writing to its own log so the two progress streams do not interleave into an unreadable transcript. (unenforced)

MEASURED 2026-10-14: the same two suites in four partitions each, eight `mix test` at once, every one on its own Postgres container. `apps/axonn` 1827 + 1986 + 1892 + 1794 = 7499 tests, the slowest partition done in 414s against 1138s for the suite in one invocation; `apps/axonn_web` 856 + 795 + 770 + 783 = 3204 tests in 361s against 720s. Against the unpartitioned run of the same tree, `apps/axonn` failed one test it had passed (a `query_canceled` under load) and `apps/axonn_web` five, all timing. `mix test.lanes` runs the lanes without the rest of `prepush`; `AXONN_TEST_PARTITIONS` sets the count.

### A shared `_build` ("Pick the run, not the suite")

MEASURED 2026-09-17: another checkout's recompile rewrote all 514 `axonn` beams in the middle of a run, which failed 5 tests with `{:error, :beam_lib, {:file_error, ..., :enoent}}`; the same run on a cloned `_build` was green.

### The retired `:screenshot_only` tier ("Tiers")

⚠️ `:screenshot_only` used to hold the last row, at "nowhere, deliberately — it asserts nothing". The exemption did not survive its own Modules column: that column said 1 and the true count was 0, because the tag named no module at all once `220b1c93` deleted the appearance matrix. A tier with a switch and no tests is the same thing this section refuses, reached from the other side, so it was retired rather than exempted (`retire-the-screenshot-only-tier`). Screenshots taken by tests that DO assert are not tiered: they go where `AxonnWeb.TestSupport.ChangeArtifacts` sends them.

### A test that did not earn `:soak` ("Tiers")

⚠️ The worked example is a test that did NOT earn it. MEASURED 2026-09-11, `Axonn.Storage.Workspace.RepositoryGrowthTest` was 68.7s of a 360.5s `apps/axonn` run — 19% of the suite in one test — priming a thousand checkpoint commits against a total disk bound, and tagging it looked obvious because its own docstring refused to measure 250 and report on 1000. Measuring what git actually did was what settled it: four loose objects and 16.23 KiB per checkpoint, dead linear, and zero packs at any sample, because a thousand checkpoints write 4000 loose objects against `gc.auto`'s default threshold of 6700. The total was the per-commit rate times the count and nothing else. The module now reads that rate twice — an early window and a late one with a gap between — which asserts what the total was only a proxy for (a checkpoint cost that grows with the history behind it) and costs 10.3s.

### The browser the driver asked for ("Tiers")

MEASURED 2026-09-15, during `move-onto-elixir-1-20`: bumping the npm pin to `playwright 1.63.0` moved the required Chromium to revision `1243` while this machine's registry held `1228` and `1234`. The driver-only probe passed, the browser suite ran, and what the operator was shown was `AxonnWeb.Browser.StudioInspectionElementTest` failing a product assertion about canvas pan and zoom (`016-FR-066`) — a day spent instrumenting a viewport that was never wrong, because the only honest diagnosis, `Executable doesn't exist at .../chromium_headless_shell-1243/...`, was two layers below the failure being reported. Note the spelling: `browsers.json` says `chromium-headless-shell` and the registry directory is `chromium_headless_shell-1243`, and headless Chromium is a different download from headed Chromium, not a flag on it. (unenforced)

### The `:real_schemas` sweep ("`async:` and the sandbox")

MEASURED 2026-09-03: 107 modules carried the tag; 85 contained no `Task`, `spawn` or `Sandbox.allow` anywhere in the file. 104 were removed. The cost of a `:real_schemas` test is the test, not the harness, so do not optimise the harness. MEASURED at the same time: provisioning a tenant is 18ms, `CREATE SCHEMA` 1ms, the whole per-test sweep 20ms -- 10.4s across 509 sweeps, 9% of the run. `synchronous_commit = off` on the test database changed nothing (118.8s to 119.8s), and pooling tenant schemas would recover about 9s of 116s. (unenforced)

### Leaked containers and volumes ("Clean up what escapes the transaction")

MEASURED: four sandbox containers up 18-19 hours, and 177 dangling Postgres volumes at 11.40 GB, because `container_delete/2` is `docker rm`, not `docker rm -v`.

### Why the no-behavior marker is an opt-out ("What makes a test evidence")

Three alternatives were rejected:

- *Infer it from the diff.* `mix mutants.check` reads `tasks.md` and nothing
  else — no git, no compilation — because a gate on the critical path that
  shells out to git is a gate that behaves differently in a worktree, in CI and
  in a fresh clone. A diff also answers the wrong question: touching `lib/` is
  not the same as changing behavior, and a config edit can change plenty.
- *A flag on the `## N.` section heading.* Cheaper to write and too coarse to be
  true: a section that mixes a doc task with an implementation task gets the
  wrong answer for half of it. It is also invisible at the line where the tick
  happens, which is the moment the author is deciding.
- *A separate file listing the behavior-changing task ids.* A second source of
  truth for something `tasks.md` already states, and it drifts the first time
  someone renumbers.

⚠️ Note the direction inverts what task 2.3 of `prove-the-suite-catches-faults`
literally asked to verify — that clause was drafted assuming an opt-in marker,
which its own instruction ("a marker an author cannot forget silently") rules
out. The instruction won.

### The overlap registry's baseline ("Examples and contracts")

MEASURED 2026-10-16, by requiring every `*_test.exs` under `apps/*/test` and `sdk/axonn_gen/test` without running it: 2114 test modules, 12073 tests. 10951 tests carry no `subject` or `scenario` tag (unkeyed, counted only). 217 keys are held by more than one test; 208 of them by several tests of one module (a `@moduletag scenario:` or one scenario split across tests), 9 across modules (contract graders and promoted tests asserting the same scenario). The 217 keys are `apps/axonn/overlap.baseline`; the examples formatter fails `prepush` only on a duplicate key outside it, and a key leaves the file when its tests are merged or re-keyed.

MEASURED 2026-10-17, after the cross-module keys were resolved: 0 keys are held by two test modules. Of the 8 the day before, 4 kept one test each and left the baseline (`studio/FR-206/S1`, `S3`, `studio/FR-216/S2`, `design/FR-412/S1`); 4 now sit in one module as several cases and stay in it (`accounts/FR-009/S4`, `design/021-FR-040/S3`, `studio/FR-206/S2`, `studio/briefing-options/S2`). The baseline holds 213 keys, every one a scenario split across one module's cases.

### Routing's suite before its companions ("Examples and contracts")

| When | Files | Lines | Tests |
|---|---|---|---|
| Before, 2026-10-16 | 51 | 7,943 | 320 |
| Before, on the pilot's base, 2026-10-16 | 50 | 7,882 | 321 |
| After, hand-made tests only | 50 | 7,560 | 306 |
| After, companions only (10 in `routing/`, 3 in `studio/`) | 13 | 855 | 43 examples, 2 properties |
| After, both | 63 | 8,415 | 351 |
| After 9a, hand-made tests only | 50 | 7,410 | 295 |
| After 9a, companions only (10 in `routing/`, 3 in `studio/`) | 13 | 302 | 26 written and 24 derived examples, 4 properties |
| After 9a, both | 63 | 7,712 | 349 |
| After 9b, 2026-10-17, hand-made tests only | 51 | 7,427 | 296 |
| After 9b, 2026-10-17, companions only (10 in `routing/`, 3 in `studio/`) | 13 | 301 | 26 written and 24 derived examples, 12 properties |
| After 9b, 2026-10-17, both | 64 | 7,728 | 358 |
| Re-measured for 9a, 2026-10-17 (load average 14.72), both | 64 | 7,728 | 358; 26 written and 24 derived examples, 0 declared outcomes uncovered; mutation score: left to the orchestrator |

Counted over `apps/axonn/test/axonn/routing/*.exs`: lines by `cat ... | wc -l`, tests as `test` and `property` definitions. The pilot's base had moved since the first row: one routing file was gone, so it is re-measured the same way. The after rows add the `VerifyDomain` step companions in `apps/axonn/test/axonn/studio/verify_domain_*_examples_test.exs`, and count each `example` as one test.

The pilot removed 15 hand-made tests and 322 lines, and added 855 lines of companions. The companions cover all ten `DomainRegistration` actions and the three `VerifyDomain` steps. The deleted tests covered four actions and the DNS proof. Measured this way, the suite grew by 533 lines. An example takes about 20 lines, most of them `given` rows. Every example pins each attribute it reads, because the seed generator fills the rest at random.

9a shrank the companions from 855 lines to 302. Named states, seed defaults and table rows removed most `given` lines. Derived examples replaced the hand-written other-tenant and wrong-state refusals, and the hand-made policy tests they cover. Both together are 170 lines below the pilot's base.

The 9b rows add the derived properties: 12 against 4, at one line less of companions. One hand-made file and 17 lines came in from other changes since 9a. Both together are 154 lines below the pilot's base, and the companions leave no declared outcome uncovered. The mutation score for `lib/axonn/routing` is not measured: `mix mutate --dry-run` over its 19 modules with functions plans 624 mutants, and each file's test closure is 605 to 1,814 test files, so every mutant runs most of the suite.

Hand-made test lines per context are `ops/baselines/hand_made_test_lines.tsv`, written by `Axonn.Examples.HandMade.write!/1`. `test/axonn/verification/hand_made_lines_test.exs` prints each context that grew past it, and fails nothing until M7.

### Surfaces before derived suites ("Surfaces and journeys")

| When | App or subset | Files | Lines | Tests |
|---|---|---|---|---|
| Before, 2026-10-17, at `802f7c2fa` | `apps/axonn_web` | 592 | 114,201 | 3,049 |
| Before, 2026-10-17, at `802f7c2fa` | `apps/axonn_admin` | 81 | 10,937 | 330 |
| Before, 2026-10-17, at `802f7c2fa` | gate subset | 3 | 634 | 17 |
| After, 2026-10-17, hand-written | `apps/axonn_web` | 612 | 116,314 | 3,095 |
| After, 2026-10-17, derived | `apps/axonn_web` | 6 | 35 | 179 derived checks, 2 journeys |
| After, 2026-10-17 | `apps/axonn_admin` | 88 | 11,667 | 347 |
| After, 2026-10-17 | gate subset | 9 | 1,340 | 40 |

`802f7c2fa` is the pilot's base, the merge base with `main`; the after rows are the change's branch. For a revision `R` and an app `A`: files are `git ls-tree -r --name-only R -- apps/A/test | grep '_test\.exs$' | wc -l`, lines are the same list through `sed "s|^|R:|" | xargs git show | wc -l`, and tests are that output through `grep -cE '^\s*(test|property) "'`. The gate subset is `git grep -l -E "gate_kind|GateKind|Studio.Gate|Shell.Gate|gate_pane|:review|:pick_design" R -- 'apps/axonn_web/test/**/*_test.exs' 'apps/axonn_admin/test/**/*_test.exs'`, counted the same way. Derived files are `test/axonn_web/surfaces/` (one `use AxonnWeb.Surface.Test` line each) and `test/axonn_web/journeys/`; their tests are registered at compile time, so the count is what `mix test` runs.

The proposal counted 596 and 82 files and a 65-file, 16,339-line gate subset. At the base the subset's pattern matches 3 files: the gate tests no longer name `gate_kind`, `GateKind` or `gate_pane`. The after subset's six other files are ones the branch added, or changed to name a gate, since the base.

The pilot deleted no hand-written test. Each gate-related test was read for the behaviours it asserts:

- `apps/axonn_web/test/axonn_web/live/studio/gate_pane_test.exs`: a refused answer is drawn beside its field with the typed value kept, then a valid one closes the gate, through `GatePane`'s submit. The derived `refusals` check draws `AxonnWeb.Shell.Gate` with the refusal already in hand, and the `:approves_the_draft` journey submits only a valid answer, so `GatePane`'s refusal wiring has no derived key. Kept.
- `apps/axonn_web/test/promoted/gate_wording_test.exs`: every `GateKind` has its own second-person sentence through `AxonnWeb.Shell.Wording`, none shared. No derived check reads `Wording`; the file grades promoted scenarios. Kept.
- `apps/axonn_web/test/promoted/the_chrome_reads_in_one_language_test.exs`: the chrome in one locale. The derived `translated` checks cover declared labels only. Kept.
- `apps/axonn_web/test/axonn_web/live/studio_page_collection_journey_test.exs`: the studio canvas's control opens the page question, the answer survives a reload, and naming nothing is refused with the question still open (`studio/FR-177`, `studio/FR-305`). The derived checks draw the `page_collection` ask alone, not the canvas around it. Kept.
- `apps/axonn_web/test/axonn_web/live/studio/routes_test.exs` (every studio press is routed once), `shell/pane_test.exs` (a kind's registered pane wraps its gate), `shell/live/panes_callback_test.exs` (a `panes/0` module without `render/1` does not compile) and `apps/axonn_admin/test/promoted/map_the_agent_system_in_the_admin/admin_atlas_test.exs` (a `:reviewer` stage role) match the pattern by name, and assert nothing a gate check derives. Kept.
- `apps/axonn_web/test/axonn_web/surface/kit_test.exs` tests the kit itself. Kept.

So no surface key is held twice and `apps/axonn/overlap.baseline` is unchanged. The routing pilot's per-context ceiling (`ops/baselines/hand_made_test_lines.tsv`) counts `apps/axonn` contexts only and has no `apps/axonn_web` figure to cite.

## From [`conventions.md`](conventions.md)

The counts and incidents behind the rules above, kept apart so that a reader
who wants the rule reads the rule first.

### Unheaded requirements ("A requirement's heading is `### Requirement: `")

⚠️ **MEASURED 2026-09-11: 33 requirements were in that state** — 20 in `openspec/specs/design/spec.md`, 13 in `openspec/specs/model-access/spec.md`, all of them Spec Kit ids carried across by the migration and never re-headed. Five in-flight MODIFIED blocks were pointing at them and reading as orphans. The prefix was added to all 33 by `drain-the-unarchived-backlog` task 3.4; no requirement text, id, or scenario changed, which is why it was done as a direct edit to the source of truth rather than through a change. (unenforced)

Making them visible immediately surfaced three real defects in `remediate-architecture-review` that the parser had been unable to report.

### The sync report cannot see a domain-less capability ("Naming")

MEASURED 2026-09-10, the sync report names nine capabilities -- accounts, agents, assets, design, metering, model-access, routing, sandbox, tenancy -- and no `studio-*` sibling is among them. ⚠️ It said eight until `Axonn.Assets` was added to `ash_domains` and this table was not, which is the drift the count is here to make visible: the sync report is derived and this page is not.

## From the engine (`agents/FR-469`)

### Per-step overhead

MEASURED 2026-10-16 with `ops/scripts/flow_overhead.exs` (from `apps/axonn`: `mix test ../../ops/scripts/flow_overhead.exs`), 200 runs per case, medians divided by five steps. Inserts and jobs count the admission too (thread, run row).

| Case | Engine | ms per step | Inserts per step | Oban jobs per step |
| --- | --- | --- | --- | --- |
| Tool pipeline, five stages | before flows | 97-103 | 10.8 | 1.0 |
| Tool pipeline, five stages | flows | 45.65 | 10.8 | 1.0 |
| Flow, five plain steps | flows | 12.09 | 2.6 | 1.0 |
| Flow, five pure steps | flows | 13.28 | 1.0 | 0.2 |
| 1,000 waiting runs, one check each | flows | 17.64 per check | 1.0 per check | 1.0 per check |

The four flows rows were taken back to back in one run on 2026-10-16. Pure steps cut inserts by 2.6x and jobs by 5x, but not wall time: 13.28 ms against 12.09 ms per step, so `PureFive` is not faster per step on this machine. A wait costs one job and one insert per check, where one sweep job would check every row.

⚠️ Wall time is load-bound. Four runs gave 77.81, 102.68, 96.96 and 179.27 ms per step while other agents ran suites on the same machine; only the middle two agree within 20%. The inserts and the jobs were identical in all four runs, so they are the comparable numbers; compare wall time only between runs taken back to back.

## The Ash tracer's overhead (`observability/FR-001`)

MEASURED 2026-10-17 with `ops/scripts/tracer_overhead.exs` (from `apps/axonn`: `mix test ../../ops/scripts/tracer_overhead.exs`): the median of 10,000 `Ash.read!` calls of one `FunnelEvent` row, with and without `Axonn.Observability.AshTracer`, interleaved in blocks of 1,000.

| Run | With | Without | Overhead |
| --- | --- | --- | --- |
| 1 | 216 us | 206 us | 4.85% |
| 2 | 213 us | 208 us | 2.40% |

Both runs are under 5%, and their medians agree within 2%. The read is a database round trip; an action that does more work pays the same fixed cost, so a smaller share.

## Test selection (`testing/FR-002`, `testing/FR-003`)

### What `test.affected` selects on an unchanged tree

MEASURED 2026-10-17 (load average 23.70) at `db29174cf`, a clean worktree, with `mix test.affected --explain --dry-run`: 1815 of 2201 test files selected. 1727 have no recorded pass in the shared store, 88 hold a file changed since their pass (`apps/axonn/dev/fakes/engine/harness/fake.ex` 66, `apps/axonn/mix.exs` 12, `apps/axonn/lib/axonn/repo/pool_size.ex` 9, `apps/axonn/lib/axonn/storage/author.ex` 1), and none is selected for any other reason. The store under the git common directory held passes for 386 files, so the second `prepush` selects nothing only after a full run has recorded the rest.
