## Context

A step ends `warned` when it returns `{:warned, text}`; the run goes on
and the gate passes. On 2026-11-09 eight steps and three
`openspec.check` checks end that way on every `--all` run of `main`,
whatever the diff. The table of D3 holds each one: what it reports, how
many, since when (`git log -S` on its baseline or ceiling), the change
that owns it, and the verdict.

Measured the same day, on a machine at load average 29:

- Gate rows: `precommit` 31 steps, `prepush` 11 (9 not in
  `precommit`), `openspec.check` 30 checks, `live` 1: 71 distinct.
- `mix gatehouse.run precommit --all`: 410 s wall, 1,373 s summed over
  steps; `boundary.packages` 400 s, `registries` 81 s, `tree_guards`
  65 s, `dead_paths` 64 s, `text` 63 s, `prompt_names` 63 s,
  `gettext` 42 s. `mix openspec.check`: 123 s. `layers`: 42 s.
- `source_rules` crashes under `--all`: `:product under
  :lagrange_kernel is not set`, from
  `Lagrange.Observability.Declarations.queues/0` called by
  `Gatehouse.SourceRules.Telemetry`. Its test-hygiene findings were
  read by calling `Gatehouse.SourceRules.TestHygiene.rules/0` directly.

## Decisions

### D1. The freeze is a tree guard over a committed step list

`ops/baselines/gate_steps.tsv` holds one row per step name of
`Ops.Gates.list/1`, by gate. The guard
`ops/test/gates/gate_freeze_test.exs` (tagged `closure: :tree`, so the
existing `tree_guards` step runs it and no step is added) asserts:

1. The file equals the names `Ops.Gates.list/1` returns today, so a
   new step cannot land without its row.
2. While `openspec/changes/end-every-gate-warning/` exists, the rows
   added against the merge base (`git show BASE:...`) number no more
   than the rows removed, unless each surplus name is cited by an open
   change's `gate_incident:` entry whose `log:` file exists and names
   a host, a commit and a time.

Alternative rejected: evaluating the base `ops/lib/gates.ex`. It needs
the base's modules compiled, and a guard that compiles two trees is
slower than the step it guards.

`openspec.check` runs the same guard through `gates.check`, so a push
that skips `precommit` still meets it.

### D2. An incident is cited in the change, with its log

```yaml
gate_incident:
  - step: dialyzer_beside
    log: evidence/prepush-2026-11-12.log
```

The log is the red server run copied from the loop host's run record:
the lines naming the host, the commit, the time and the failed step.
`Gatehouse.OpenSpec.Metadata` learns the key; a commit trailer was
rejected because a squash or a rebase drops it and the guard cannot see
it before the commit exists.

### D3. The verdicts

| Step | Reports | Count | Since | Owner | Verdict |
|---|---|---|---|---|---|
| `source_rules` | `hygiene_ceiling` rows over | 31 hits, 12 rows | 2026-10-29 | none | A: about 25 test edits in 6 packages |
| `prompt_names` | `mix host.person` in `accounts_exist.yml` | 1 | 2026-11-07 | template change 1.2 | B: an error; allow entry to 2026-11-20 |
| `layers` | compile-connected edges over | 17 | 2026-10-25 | none | A: cut or record 17 edges |
| `package_surface` | unused, dead, test-only, data | 617 | 2026-10-23 | surface change | C for 497 unused; A for 92; then B |
| `deprecations` | delegates with no date | 3 | 2026-11-06 | none | A: three removal dates |
| `registries` | computed keys not checked | 56 | 2026-10-29 | none | C: delete the line, on the owner's yes (D8) |
| `rule_tests` | files not in the baseline | 10 | 2026-10-26 | this change, 4.2 | B: triage, then an error |
| `spec bytes` | testing spec over 160,000 | 1 | 2026-11-05 | split change | B: an error after the split |
| `person files` | legacy markers, misplaced files | 64 | 2026-11-06 | queue change 5.2 | A: one migrate run |
| `scr status` | accepted SCR without a decision | 1 | 2026-11-07 | queue change 5.2 | A: a person fills `By:` |

A: fix the warned items now. B: an error, after the named change, by
its date. C: delete the report: it duplicates another check or no one
acts on it.

- `registries` "computed keys not checked": a `config` key built at
  run time cannot be keyed, so the line has no fix path. Where a
  package reads its env is already checked by `package_surface`'s env
  reads (`platform/FR-063`).
- `package_surface` "no other package names it": 497 lines, none
  acted on since 2026-10-23. A module's tier answers whether others
  may name it; `declare-the-public-surface-in-one-place` drops the
  class from its merged step.

The counts behind the rows:

- `source_rules`: `packages/gatehouse` (no `test.ceiling`)
  internet_host 1, polls 1, process_internals 3, sleep 4,
  support_require 1, tmp_dir 4; `lagrange_billing` support_require 5;
  `lagrange_host` (no file) sleep 1; `lagrange_loop` (no file) polls 3,
  sleep 2; `lagrange_model_access` tmp_dir 12 > 8; `lagrange_storage`
  polls 2.
- `layers`: `ops/baselines/compile_connected.tsv` engine 109 > 99,
  loop 6 > 0, host 1 > 0.
- `package_surface`: 497 unused, 67 dead, 21 test-only, 4 data rows
  not in `surface.baseline`, the env reads, an options ceiling and 3
  stale baseline rows.
- `deprecations`: the three `@deprecated` delegates of
  `Lagrange.Hosting.Publish.MigrationClassifier`; Axonn still calls the
  module.
- `registries`: queues 3 (`teardown.ex:162`, `:169`,
  `tenant_worker.ex:61`), config 53.
- `person files`: 40 legacy markers, 10 files outside `person/`, 14
  `{person: machine}` with no file, in 33 changes.
- `scr status`:
  `keep-a-no-op-compile-from-rewriting-the-build/scr/001`.

### D4. A warning has an owner and an end

`Gatehouse.Step` gains `warns: [change: "id", until: ~D[...]]`
(`verification/FR-1176`). `Gatehouse.Gates` appends `(until DATE,
CHANGE)` to a warned step's text. In `prepush` and `openspec.check`, a
warned step ends `failed` when it declares no `warns:`, the date has
passed, or the change is neither open nor archived. `precommit` never
turns a warning into a failure: a commit keeps its fast path, and a
diff that adds a hit is already refused by each step's own ratchet.
`mix gatehouse.brief --gates` prints the field.

### D5. Steps that check the same thing

Recorded for `run-fewer-quieter-gates-within-a-budget`; this change
merges none of them.

- `deprecations` (precommit) / `deprecations --fail-after 30`
  (prepush).
- `gettext` (precommit, diff) / `gettext` (prepush, whole tree).
- `compile` / `boundary.packages`: both compile with warnings as
  errors.
- `layers` / `boundary.packages`: both check reference direction.
- `boundary.packages` / `package_surface` / `registries`: one
  `surface` step in `declare-the-public-surface-in-one-place`.
- `package_surface` env reads / `registries` config keys.
- `prompt_names` / `doc_links`: both resolve named paths.
- `quarantine` / `test.quarantine`.
- `openspec.ids.check` / `unreserved ids`.
- `cited ids` / `cited ids lowered`.
- `bookkeeping.raises` / `raise decided` (both
  `verification/FR-1093`).
- `person files` / `scr status`: one migrate run settles both.

### D6. The requirements that said a warning never ends

`testing/FR-059` said no gate blocks on a ceiling, and
`testing/FR-085` that `rule_tests` never fails a gate. This change
modifies both: `precommit` still only reports, and in `prepush` and
`openspec.check` the report ends by `verification/FR-1176`. Each is
copied in full with only those sentences changed; their titles and
scenarios stay, so the open changes that also modify `testing/FR-059`
keep matching it.

`testing/FR-297` says dependency advisories never block a release. It
is left as it is: `deps.audit` declares `warns: :report`, so its
warning stays a report in every gate (SCR-004).

`platform/FR-213` is left as it is. It already says the step fails;
the step runs in report mode only because `ops/lib/gates.ex` waits on
`make-the-principles-template-product-neutral` task 1.2, and the
requirement is still in the open change
`validate-the-platforms-prompts`, not in a living spec a delta can
modify.

`split-the-testing-capability` moves `testing/FR-059` to `gates`
(its SCR 001 orders the open modifiers). If it archives first, this
change's `testing/FR-059` block moves to `specs/gates/spec.md` before
this one archives.

### D7. Person steps go through the queue

Task 3.6 (the SCR decision) and task 4.1 (the `prompt_names` allow
entry) are queued through `queue-every-persons-decision-in-one-place`,
not left to their owner changes, so the owner answers them in one place.

### D8. Deleting a check waits for the owner

Removing a check is the owner's call under the standing permissions.
Task 5.1, deleting the `registries` computed-keys report, carries the
verdict and waits for the owner's yes before any code changes.

### D9. The `rule_tests` triage

The ten files over `ops/baselines/rule_tests.tsv` on 2026-11-05:
`ops/test/promoted/split_the_framework_into_its_own_repo/package_names_its_dependencies_test.exs`,
`packages/gatehouse/test/gatehouse/boundary_adopt_test.exs`,
`packages/lagrange_admin_kit/test/platform/package_docs_test.exs`,
`packages/lagrange_gen/test/lagrange_gen/templates_test.exs`,
`packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/new_app_test_tree_test.exs`,
`packages/lagrange_kernel/test/lagrange/platform_row_level_security_test.exs`,
`packages/lagrange_kernel/test/lagrange/product/upgrade_layout_test.exs`,
`packages/lagrange_kernel/test/lagrange/product/wiring_test.exs`,
`packages/lagrange_model_access/test/lagrange/platform/first_run_schema_test.exs`
and `packages/lagrange_storage/test/lagrange/storage/package_defaults_test.exs`.

Each is moved, re-scoped or recorded. A rule over declarations a DSL
owns moves into that DSL's verifier (`testing/FR-084`) and the test
becomes a verifier fixture test. A test of a source tool over its own
fixture files means the detector is wrong: `RuleTests` stops counting a
file whose enumeration is confined to a fixture directory, with a test
under `testing/FR-085`. Otherwise a person adds the row.

## Reuse record

- The `tree_guards` step and `closure: :tree` tag
  (`ops/test/gates/local_play_test.exs`) carry the freeze guard.
- `Gatehouse.OpenSpec.Metadata` already reads `.openspec.yaml`; one key
  is added.
- The `{:warned, text}` result of `Gatehouse.Gates` stays; FR-1176
  decides only its end.

## Enforcement

- `verification/FR-1175`: `ops/test/gates/gate_freeze_test.exs` under
  `tree_guards` and `gates.check`.
- `verification/FR-1176`:
  `packages/gatehouse/test/gatehouse/step_warns_test.exs`.

## Risks / Trade-offs

- A real gap found by hand, not by a red server run, cannot add its
  step during the freeze. The owner chose that; such a check goes into
  an existing step or waits.
- A date that passes turns `prepush` red for every lane at once. The
  date is the owner change's end, and moving it is a one-line edit
  logged in the change.
- The `source_rules` crash hides its own warnings; D3's counts were
  read around it.

## Migration Plan

1. Land the guard and the step list (tasks 1.x) with the freeze on.
2. Add `warns:` and its end (2.x); every step that warns today gets
   its entry in the same commit, dated by D3.
3. Pay, convert and delete by D3 (3.x to 5.x).
4. Run the freeze-end check (6.1) and archive. Archive removes the
   change directory, and the guard stops refusing additions.

Rollback: delete the guard file; `gate_steps.tsv` is inert alone.

## Open Questions

None. The coordinator settled the earlier two on 2026-11-09; they are
D6 and D7.
