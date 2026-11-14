## Context

Read on 21c70d247, 2026-11-14.

- `Gatehouse.Mutation.Scope` parses a file with columns and token metadata and walks `defmodule` bodies, keeping only `def` and `defp` clauses; everything else in a module body is skipped.
- `Gatehouse.Mutation.Operators.variants/1` yields, per site in one clause, a whole rebuilt clause; `Mutant.patch` is `{clause meta, mutated clause}`.
- `Gatehouse.Mutation.Runner.write_prelude/4` replaces the clause whose meta matches in the file's quoted form, writes the whole file's mutated form as ETF and has a prelude `Code.compile_quoted/2` it with `ignore_module_conflict`. The whole module is already recompiled for every mutant; only the planner is limited to `def` bodies.
- The prelude reaches the suite only if the app's `test_helper.exs` (or `LagrangeTestKit.start/1`) runs `Code.require_file(System.get_env("GATEHOUSE_MUTANT"))`. Nothing checks that it did.
- The runner picks test files by `Gatehouse.Tests.Closure.affected_in/3`, runs a baseline per mutated file, then every mutant against every picked file. No cache, no budget.
- `Gatehouse.Tests.Closure.keys_in/3` gives each test file a content key over its closure and takes a `keep` filter, so a key without one file is one call.
- `Lagrange.Loop.Inbox.open/2` opens an item unless an open one has the same `key`; `close/3` closes open items under a key prefix except a keep list.
- `loop_host` installs per-account user timers from rows of `lagrange_loop_repos` (`tasks/green_full.yml`, `lagrange-green-full.timer.j2`): the pattern for the weekly unit.

## Best practices

What the industrial record says, and what this change takes from it.

- **Changed code, in review, not a whole-tree score.** Google's mutation testing (Petrovic and Ivankovic, "State of Mutation Testing at Google", ICSE-SEIP 2018; "Practical Mutation Testing at Scale", 2021) surfaces mutants on the changed lines of a code review, a few per change, as findings a reviewer can act on. It never blocks a submit and keeps no global mutation score target. Here: the diff scope stays the default (`verification/FR-021`), narrowed by focus (`FR-1267`), and no gate reads a result (`FR-020`).
- **Suppress unproductive mutants.** Google skips "arid" nodes (logging, tracing, plain configuration) and keeps the operator per line that developers find useful; feedback on unproductive mutants drives the suppression. Here: `arid:` (`FR-1264`), an operator set per product, and an accept list for equivalent mutants (`FR-1270`).
- **No survivor percentage target.** Goodhart's law: once a share is the target, tests get written to kill mutants (assertions on incidental values) and code gets moved out of scope, and the share stops measuring fault detection. A survivor is a question about one line, answered by a test or an accepted reason. So no ceiling, no score in a gate; the report keeps `verification/FR-027`'s per-module score for reading only.
- **Pay once per change of code.** Cost should follow edits, not runs: incremental results (`FR-1262`), coverage-guided test choice (`FR-1261`), and a budget (`FR-1263`) so a long tail never blocks anyone.
- **Spend the budget where faults cost most.** Money, quantities, tenancy, policies and state machines are named by `focus:`; a rotation (`FR-1268`) gives each of them a regular turn instead of mutating everything rarely.

Borrowed from `muex`: coverage-guided selection of the tests per mutant, an operator set chosen per run, and the idea of a framework-aware preset (here Ash). Not borrowed: its per-test-file coverage phase (the 279 `--cover` processes of 2026-11-06), its survivor share threshold, and its separate report format.

## Decisions

### D1. No gate, one invoker more

`verification/FR-020` keeps its rule and names what is new: built-in steps and presets are in its scope (S2 reads `Gatehouse.Steps` and `Gatehouse.Preset`), and the weekly unit is the one non-person invoker. The weekly run writes no verdict row at all: a mutation result is not a property of a tree that gates compare (`deployment/FR-359` rows stay for proofs).

### D2. The loader probe rides the baseline

The baseline already runs each app's picked tests unmutated. It now sets `GATEHOUSE_MUTANT` to a probe prelude that writes `GATEHOUSE_MUTANT_LOADED` (a path in the run's work directory) and, when narrowing is on, cover-compiles the mutated modules (D3). A green baseline without the marker means the helper never loaded it: the app's mutants are `not_run` with reason `loader` (a new field `Mutant.reason`), the CLI prints `<app>/test/test_helper.exs: add if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)` and exits 1 at the end. Cost: one file write per baseline. Rejected: reading the helper's text for the line, which misses a helper that loads it through `LagrangeTestKit.start/1` or a product helper.

### D3. One covered baseline, serial, cached by closure keys

The probe prelude calls `:cover.compile_beam/1` on the mutated file's modules only (a handful, not the app) and adds an ExUnit formatter that on `{:module_started, _}` resets those modules and on `{:module_finished, m}` reads `:cover.analyse(mod, :calls, :line)` and appends `{test file, executed lines}` to a JSON file. Attribution needs one test module at a time, so the covered baseline runs with `--max-cases 1`; it is paid once per cache key, and its pass also stands for the baseline (its elapsed time sets the default timeout). Key: SHA-256 of the sorted `{test, key}` pairs from `Closure.keys_in/3` of the picked tests plus the engine version; value under `_build/mutation/cover/<key>.json`. A clause's tests are those whose executed lines meet `first..last` of the clause; for a `def` with several clauses, each clause is its own range. A module-body mutant (D6) is evaluated at compile time, which cover cannot see, so it runs every picked test file.

Rejected: per-test-file `--cover` runs (the 2026-11-06 bug); line-level selection as the primary choice (the closure stays the superset, `testing/FR-001`); concurrent covered runs with per-process attribution (ExUnit runs async modules in shared processes).

### D4. Result cache keyed by the clause, not the file

Key: SHA-256 of the mutant's stable key, the hash of every clause of its function (or its DSL section), the operator set's names, the engine version, and the `Closure.keys_in/3` keys of the tests it ran computed with `keep` rejecting the mutated file. Excluding the mutated file is what lets an edit to `b/1` keep `a/1`'s results; the clause hash covers the function itself. Stored one JSON per mutated file under `_build/mutation/results/`, entries with their write date; `cache_days:` (28) ages them out so a stale reuse lasts at most four weeks. The stable key is `{file, module, function or section, operator, occurrence, from, to}`: it survives line moves, unlike the current `id` (`file:line:operator:n`), which stays for the CLI.

Risk accepted: a change to another function of the same file that changes what `a/1`'s tests reach can leave a cached `killed` that would now survive. The age-out and the rotation's weekly re-runs bound it; no gate reads the result.

### D5. The budget is a deadline on the job stream

`--budget-minutes` sets a deadline at start. The job stream (`Task.async_stream` in the runner) checks it before taking the next mutant; after it, every queued mutant is `not_run` with reason `budget`, and running ones get the timeout path (TERM, grace, KILL of the process group) and the same outcome. The covered baseline and baselines count against it. Exit 0: a budget is a choice, not a failure.

### D6. Operator sets, arid calls and the Ash route

`Operators` becomes a registry: each operator a module-local function tagged with its name and preset. `mutation: [operators:]` resolves names and presets into a set at settings load; the set's sorted names enter the cache key. `arid:` is a list of `{module, function}` or `{module, function, arity}`; `sites/3` returns `[]` for a call matching one, so nothing under it is mutated. `Logger` matches any function of `Logger`.

`:decimal` matches `{{:., _, [alias, fun]}, _, args}` where `alias` expands to `Decimal` through the file's `alias` forms (collected by `Scope` while walking).

`:ash` adds a second unit kind to `Scope`: in a module whose body has `use Ash.Resource`, each top-level call `policies do ... end` (and the other sections of `verification/FR-1266`) is a unit `%{kind: :dsl, name: section, meta: call meta, node: call, first, last}`. Its mutants patch `{call meta, mutated call}` exactly as a clause does; `write_prelude/4`'s prewalk replaces any node whose meta matches, not only `def`/`defp`. Because the prelude compiles the whole file, the mutated resource is the whole module recompiled with Spark transformers and verifiers; a refusal raises in `Code.compile_quoted/2` and ends `invalid` through the existing status 97. Callers compiled against the resource are not recompiled: Ash reads policies, actions, validations and changes from the resource's persisted DSL at runtime, so those mutants are seen; a domain code interface or anything inlined at compile time is not, and such mutants can survive falsely (Risks).

Operators: `policy_flip` rewrites the call name `authorize_if` to `forbid_if` and back; `expr_comparison` runs the `comparison` flips only inside `{:expr, _, [_]}` nodes; `allow_nil` swaps the `allow_nil?` literal in an `attribute`/`argument` block or keyword list, and adds `allow_nil? false` where it is absent (Ash's default is `true`); `drop_entry` removes one `change` or `validate` call from a `do` block or a list.

### D7. Focus narrows the default, never a named scope

`focus:` uses `Gatehouse.Glob` like `sources:`. With focus set, the diff scope filters to focus files and the CLI prints `N changed functions outside focus (--all-changed to mutate them)`. A product that sets no focus keeps today's behaviour. RESHER's starting list is its call: money, quantity, tenancy, policy and state-machine modules.

### D8. Rotation history

`_build/mutation/history.json`: `{unit key => %{hash, finished_at}}`, where the unit key is `{file, module, function or section}`. Ordering: never run, then hash changed, then `finished_at` ascending; ties by file and line. The rotation plans units in that order and stops planning once the sum of each unit's last measured duration (from history, default the mean of known units) passes the budget, so it plans about what fits; the budget (D5) still ends the run exactly. A unit is written only when none of its mutants is `not_run`. `_build` keeps it out of git and per clone, which is why the weekly unit keeps its clone (D9).

### D9. The weekly unit

`loop_host` gains `tasks/mutation_weekly.yml`, included when `lagrange_acct_mutation_rows` (rows with `mutation: true`) is non-empty, and an absent-state branch otherwise, as `green_full.yml` does. Units: `lagrange-mutation-weekly.timer` (`OnCalendar={{ lagrange_loop_mutation_schedule }}`, default `Sun *-*-* 04:00:00`, `Persistent=true`) and a oneshot `lagrange-mutation-weekly.service` with one `ExecStart=-` per row calling `files/lagrange-mutation-weekly MIRROR REPO BUDGET`. The script keeps `~/.local/state/lagrange/mutation/<repo>` as a clone of the mirror, fetches and resets it to `main`, cleans everything but `_build` and `deps`, runs `mix deps.get` and then `MIX_TEST_PARTITION=_mutants mix gatehouse.mutate --rotate --budget-minutes BUDGET --to-inbox`, logging to `~/loops/logs/mutation-<repo>-<date>.log`. It takes a heavy-run seat as the nightly proof does, so it never runs beside a prepush on the same seats. Default budget: 240 minutes (a guess; task 6.2 replaces it with a measured value).

`--to-inbox` calls `mutation: [inbox:]`, a `Gatehouse.Mutation.Recorder`. `Lagrange.Loop.MutationInbox.record/2` opens, per survivor, an item `kind: "mutation_survivor"`, addressee `orchestrator`, `key: "mutation:<unit key>:<stable key hash>"`, reason the survivor's line (`verification/FR-024`), evidence the report path; then, per unit the run finished, `Inbox.close(root, "mutation:<unit key>:", survivors of that unit)`, so a killed or accepted survivor's item closes and units the rotation did not reach keep theirs. A non-zero exit of the task makes the script open one item `kind: "mutation_weekly_failed"` naming the log, through `mix lagrange.loop` in the same clone.

### D10. Accept rows, keyed and merged

`test/mutation_accepted.tsv` (setting `accepted:`), one row per stable key: key hash, unit, operator, from, to, reason, date. Writing goes through `Gatehouse.Bookkeeping`'s keyed rows so two lanes accepting different mutants merge (`verification/FR-050`). The planner drops accepted mutants after planning and counts them; a row whose unit is planned and whose key matches no mutant is printed `stale accepted row <path>:<line>`. `--equivalent` is a new flag beside `--accept` (`verification/FR-026`), which keeps writing `Survivor-accepted:` under a task for a change's record. Rejected: an in-source comment annotation, which `Code.string_to_quoted/2` drops, which moves with refactors silently, and which Ash DSL lines make noisy; it stays an open question.

## Risks

- A covered baseline serial run is slower than the parallel baseline once per key; on a large picked set it can cost minutes. It is paid once per test content, and `--no-narrow` is the exit.
- Cover-compiling a module that a test also hot-reloads, or a NIF module, can fail; the probe then writes no coverage, the runner logs it and falls back to every picked test for that file.
- Ash mutants can survive falsely where a caller inlined the resource at compile time (D6); the summary marks `:ash` survivors so a reader checks them first.
- A rotation on a clone that lost `_build` restarts from never-run units; that is only lost order, not lost results.

## Fault-injection plan

Every behaviour task names an edit that must turn its tests red and the oracle that tells a wrong implementation from a right one. Tests use the fixture project of `packages/gatehouse/test/fixtures/mutation_project.exs` (as `mutation_test.exs` does), extended with a second app, a helper without the loader, a `Decimal` module and a small Ash resource; the role test plays `loop_host` locally as `loop_host_green_proof_test.exs` does.

## Measurements

- `MEASURED 2026-11-14`: RESHER prepush with `mutants.check`, 10 h 22 min, 2430 mutant runs over 31 files, not finished (owner's report; `docs/agents/measurements.md`).
- `MEASURED 2026-11-06`: RESHER `mutants.check` on a three-module diff, 4 h 18 min 44 s, 279 `--cover` processes, 8 mutants (RESHER `docs/agents/measurements.md` line 68).
- Not measured: the covered baseline's cost against a plain one, and the weekly mutant rate on the loop host. Tasks 2.1 and 6.2 measure them.

## Open questions

- Q1. Equivalent mutants: accept file or in-source annotation? Pick: the file (D10).
- Q2. `--to-inbox` through a second setting `inbox:` or by making `recorder:` a list? Pick: `inbox:`, one module per destination, no ordering rules.
- Q3. Should the diff scope honour `focus:` by default (D7)? Pick: yes; a product without focus is unchanged.
