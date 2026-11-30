# SCR-001: thirteen surface rows replace a practice that no hygiene rule names

Status: accepted

Recommended: option (a). A row whose practice no hygiene rule covers lists `replaces: []`. `testing/FR-055/S1` then reads "the hygiene rules it replaces, if any", and task 2.1 drops the stale names instead of inventing a rule for them.

## Trigger

Signature: approved text cannot be met as written
Criterion: `testing/FR-1537`, design D2 and Risks; `testing/FR-055/S1`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

`testing/FR-1537`: the `package_surface` step SHALL fail on a name in a surface row's `replaces:` that is not the name of a rule of the configured hygiene rule set.

`testing/FR-055/S1`: the surface holds each entry "with a practice anchor, the hygiene rules it replaces and an example path that exists". Its test asserts `row.replaces != []` (`ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs:152`).

Design, Risks: "[A row whose every name is dropped has an empty `replaces:`, which the surface test refuses] -> such a row keeps the rule its entry replaces in practice, or the task names the row for a person."

## Why the lane cannot satisfy it

MEASURED 2026-11-26 on 130.17.17.61, as dev1, on lane/kittails-1126 (land/mergewave5-1126 431f1b630); re-measured 2026-11-29 on origin/main 45c94a4bb by lane tkfinish-1129, the counts and line numbers below are of that main. `LagrangeGen.TestHygiene.rules/0` holds 15 rules: `sleep`, `polls`, `put_env`, `os_env`, `process_internals`, `wall_clock`, `internet_host`, `support_require`, `oban_testing_use`, `sandbox`, `tmp_dir`, `link`, `git_init_branch`, `sync_no_reason`, `setup_rebuilds` (`packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex:32` to `:188`).

The `replaces:` names that match no rule are 13 on main 45c94a4bb: the 12 of design, Evidence (D2) and `hand_built_object_store` (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:214`), added by give-a-product-the-kit-object-store. The refusal and hand-line rows the 11-26 lane saw came with an unlanded draft and are not on main.

For 7 rows a rule covers the entry's practice, and a rename is honest:

| Row | Today | Rename to | Why |
| --- | --- | --- | --- |
| `LagrangeTestKit.start_platform/1` (`lagrange_test_kit.ex:32`) | `shared_mode`, `hand_tree` | `sandbox` | the sandbox rule matches `Sandbox.mode`, the shared owner P6 replaces; `hand_tree` has no rule |
| `use LagrangeTestKit.DataCase` (`:38`) | `shared_mode`, `on_exit_teardown`, `sandbox`, `sync_no_reason` | `sandbox`, `sync_no_reason` | `shared_mode` duplicates `sandbox`; `on_exit_teardown` has no rule |
| `use LagrangeTestKit.Shares` (`:44`) | `shared_mode` | `sync_no_reason` | a claimed share lets the module run async instead of `async: false` |
| `use LagrangeTestKit.ConnCase` (`:50`) | `browser_test` | `sandbox`, `sync_no_reason` | the conn case runs `DataCase.setup_sandbox/2` and takes `async:` as the data case does (`packages/lagrange_test_kit/lib/lagrange_test_kit/conn_case.ex:68`) |
| `Database.committing_tenant/2`, `committed/3`, `delete_tenant!/2` (`:56`, `:62`, `:68`) | `shared_mode` | `sandbox` | they check out with `sandbox: false` in place of a hand `Sandbox` call (`database.ex:424`, `:455`) |

For 13 rows no rule covers the entry's practice. Each would end with an empty `replaces:`, which `kit_surface_test.exs:152` refuses, or would name a rule the entry does not replace, which makes the README table wrong again:

| Row | Today | Practice |
| --- | --- | --- |
| `Queries.capture_queries/2`, `trace_queries/2` (`:140`, `:146`) | `hand_attached_query_handler` | wait-on-events |
| `Seed.seed!/3` (`:164`) | `action_chains` | seed-state-directly (P8, no rule) |
| `TenantIsolation.assert_isolated/2`, `assert_tenant_required/2` (`:170`, `:176`) | `hand_written_isolation_tests` | lowest-layer (P1, no rule) |
| `@tag :quarantine` (`:183`) | `retry`, `skip` | quarantine-with-an-owner (P13, no rule) |
| `ConnCase.as_owner/2` (`:189`) | `basic_auth_header` | lowest-layer |
| `LagrangeTestKit.start/1` (`:208`) | `ad_hoc_excludes` | declared-tiers (P17, no rule) |
| `LagrangeTestKit.objects_env/1` (`:214`) | `hand_built_object_store` | hermetic |
| `Lagrange.Platform.Test.settle/1` (`packages/lagrange_kernel/test_kit/lagrange/test_kit/test.ex:17`) | `platform_mechanics` | drain-once (P7, no rule) |
| `Lagrange.Engine.Test.settle/2` (`packages/lagrange_engine/test_kit/lagrange/test_kit/test.ex:343`) | `platform_mechanics` | drain-once |
| `Lagrange.Engine.Test.Generators.run/1`, `project/1` (`:349`, `:355`) | `action_chains` | seed-state-directly |

The proposal's other route, moving a prose name into the row's `practice` text, is closed too: `practice` is an anchor that `entry_findings/4` and `kit_surface_test.exs:149` look up as `{#anchor}` in `docs/agents/testing-practices.md`.

## Fault layer

Spec

## Proposed replacement

Option (a), recommended:
- `testing/FR-055/S1`: "... each with a practice anchor, the hygiene rules it replaces (none when no rule covers its practice) and an example path that exists".
- `kit_surface_test.exs:152` keeps `is_list(row.replaces)` and `Enum.all?(row.replaces, &is_atom/1)` and drops `row.replaces != []`. This needs `Test-Rewrite:` from a person.
- Task 2.1 renames the 7 rows above and leaves the 13 rows with `replaces: []`. The README table prints an empty cell.

Option (b): each of the 13 rows keeps the nearest rule (for example `polls` for the queries helpers and the quarantine tag, `oban_testing_use` for both `settle` rows). No spec change, but the README again names rules the entries do not replace, the defect this change fixes.

Option (c): one hygiene rule per practice (action chains, hand isolation tests, ad-hoc excludes and the rest). It is a proposal's Non-Goal and a change of its own.

## Behavior change?

**NO** for (a): the step's findings are the same; only an empty `replaces:` becomes allowed.

## Blast radius

contained
Capabilities affected: test-kit

## Downstream regeneration required

- [x] specs/test-kit/spec.md (`testing/FR-055/S1` text, by a MODIFIED delta in this change)
- [x] `ops/test/promoted/publish_the_test_kit_as_one_surface/kit_surface_test.exs:152` (person commit, `Test-Rewrite:`)
- [x] tasks.md 2.1 text: "rename the 7, empty the 13"

## Alternatives considered

- Commit 1.1 alone and leave 2.1 open: rejected, "the real kit passes its own check" goes red on the 13 rows above and the lane cannot be queued.

## Prepared work

Task 1.1 (the S1 test and the finding of design D1) is written and kept outside git as `~/lanes/kittails-1126-check-each-kit-1.1.patch` on dev1 (130), copied 2026-11-29 to `~/orch/tkfinish-1129-checkkit-1.1.patch` on dev2, ready to apply once a decision is recorded here. It has not run on 178.

## Decision

By: person (standing permission 13, orchestrator pick)
Date: 2026-11-30
Rationale: option (a); an empty `replaces:` is honest for a row whose practice no hygiene rule names, and a new rule per practice is a change of its own.
