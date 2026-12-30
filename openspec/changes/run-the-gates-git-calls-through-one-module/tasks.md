## 1. The module

- [ ] 1.1 Create `packages/gatehouse/test/gatehouse/git_test.exs` with a `# protects:` header for `gates/FR-081`, and write `S1` and `S2` first over a `Gatehouse.GitFixture` repository, red while no `Gatehouse.Git` exists. Then add `packages/gatehouse/lib/gatehouse/git.ex` with `cmd/3`, `run/3`, `lines/3` and `executable/1` as design D1 states, tier `:public`, and record it with `mix gatehouse.api --write gatehouse`. Verify `S1`, `S2`, a `lines/3` case and a `trim:` case, and `mix gatehouse.api`. Oracle: `run/3` that trims by default turns `changed_files.ex`'s untrimmed output into a different list, which the `trim: :none` case catches. {tokens: 30000}
  Fault-injection: `executable/1` reading `Config.override(:git)` before `opts[:git]`.
  Caught-by: `gates/FR-081/S2` in `git_test.exs`.

## 2. The helpers of `gatehouse`

- [ ] 2.1 Write characterization tests first for `Gatehouse.Ceilings`, `Gatehouse.ChangedFiles`, `Gatehouse.CommitGate`, `Gatehouse.Mutation.Scope` and `Gatehouse.Review.Benchmark` (no test names them today, design.md Evidence): one test per helper caller that reads a success and one that reads a git failure, green on the base, in `packages/gatehouse/test/gatehouse/git_helpers_characterization_test.exs`. Verify the file is green on the base. {tokens: 40000}
  Fault-injection: `ChangedFiles.list/2` trimming each path's trailing space.
  Caught-by: the `ChangedFiles` success case of `git_helpers_characterization_test.exs`.
- [ ] 2.2 After 1.1 and 2.1, move the helpers of `base.ex`, `bookkeeping/at_base.ex`, `bookkeeping/lower.ex`, `catches.ex`, `ceilings.ex`, `changed_files.ex`, `commit_gate.ex`, `friction.ex`, `gates.ex`, `githooks.ex`, `handback.ex`, `handback/reap.ex` and `handback/slot.ex` onto `Gatehouse.Git` as design D1 states, each keeping the shape its callers read. Verify `git_helpers_characterization_test.exs` and the existing tests of these modules (`base*_test.exs`, `bookkeeping*_test.exs`, `catches_test.exs`, `friction*_test.exs`, `githooks*_test.exs`, `handback*_test.exs`) green. Oracle: a helper moved to `run/3` without its trim fails the `Base.ref/1` test that compares a sha with no newline. {tokens: 60000}
  Fault-injection: `handback.ex`'s helper returning `{:error, _}` where its callers match `:error`.
  Caught-by: the handback test that reads a failed `merge-base` in `handback_test.exs`.
- [ ] 2.3 After 2.2, move the helpers of `heavy_run/pull.ex`, `lane_report.ex`, `maintain.ex`, `merge_drivers.ex`, `mutation/scope.ex`, `package_surface/api.ex`, `pass_import.ex`, `push.ex`, `review/benchmark.ex`, `review/diff.ex`, `source_rules.ex`, `source_rules/new_exports.ex`, `source_rules/test_hygiene.ex`, `tests/affected.ex`, `tests/risk.ex`, `tier.ex` and `worktrees.ex`, keeping `SourceCache.once/2` around the two memoized calls and the `LC_ALL=C` env of `source_rules.ex:411`. Verify the characterization file and those modules' existing tests (`lane_report_test.exs`, `maintain_test.exs`, `merge_drivers_test.exs`, `package_surface/api*_test.exs`, `pass_import*_test.exs`, `push*_test.exs`, `review/diff_test.exs`, `source_rules_test.exs`, `tests/affected*_test.exs`, `tests/risk_test.exs`, `tier*_test.exs`, `worktrees_test.exs`) green. Oracle: dropping `LC_ALL=C` changes the sort of the `source_rules` listing on a host with another locale, which the source-rules listing test with a non-ASCII path catches. {tokens: 60000}
  Fault-injection: `tests/affected.ex`'s helper returning `[]` on a failed diff instead of crashing.
  Caught-by: the bad-base case in `git_helpers_characterization_test.exs`.

## 3. The helpers of `gatehouse_openspec`

- [ ] 3.1 Write characterization tests first for `Gatehouse.OpenSpec.IdClaims`, `IdReservations`, `PersonBranches` and `PersonMigration` in `packages/gatehouse_openspec/test/gatehouse/open_spec/git_helpers_characterization_test.exs`, green on the base. Then move the helpers of `id_claims.ex`, `id_reservations.ex`, `lane.ex`, `lane_done.ex`, `lane_new.ex`, `lane_push.ex`, `metrics/history.ex`, `person_branches.ex`, `person_migration.ex`, `renumber.ex`, `task_commit.ex` and `unreserved_ids.ex` onto `Gatehouse.Git`, `lane_done.ex` and `lane_push.ex` passing their `git` argument as the `git:` option. Verify the characterization file and the existing `lane*_test.exs`, `renumber_test.exs`, `task_commit_test.exs` and `unreserved_ids_test.exs` green. Oracle: `id_claims.ex` losing its `Task.async` timeout hangs its unreachable-remote case past the test's timeout. {tokens: 60000}
  Fault-injection: `lane_push.ex` ignoring its `git` argument.
  Caught-by: the stub-git case of `lane_push_test.exs`.
- [ ] 3.2 Count what is left: `git grep -n 'System.cmd("git"' -- packages/gatehouse/lib packages/gatehouse_openspec/lib` and the executable sites of design.md Evidence. Record the files and the count in design.md, Migration, as `MEASURED <date>`. Verify no file of tasks 2.2, 2.3 or 3.1 still defines a private runner (`git grep -n 'defp git\(_lines\)\?(' -- packages/gatehouse*/lib` lists only `protected_paths.ex`, which parses commands and runs none). {no-behavior: a count} {tokens: 8000}

## 4. The rule

- [ ] 4.1 After 3.2, write `gates/FR-081/S3` first in `packages/gatehouse/test/gatehouse/source_rules/project_rules_test.exs`, red while no rule exists. Then add `git_through_one_module` to `Gatehouse.SourceRules.OutsideCalls` with `only_in/5` (design D2) and the `git_through_one_module` row of `ops/seams.exs` holding exactly the files task 3.2 recorded. Verify `S3`, the other cases of `project_rules_test.exs`, and `mix gatehouse.step source_rules` green on the tree. Oracle: a matcher that only sees `System.cmd/3` misses a two-argument `System.cmd("git", args)` call, which `S3`'s second fixture holds. {tokens: 30000}
  Fault-injection: the rule skipping files under `gatehouse_openspec`.
  Caught-by: `gates/FR-081/S3` with its fixture under `packages/gatehouse_openspec/lib`.

## 5. Gates

- [ ] 5.1 Run `mix precommit`, the `gatehouse` and `gatehouse_openspec` suites, `mix gatehouse.openspec.check` and `openspec validate run-the-gates-git-calls-through-one-module --strict`; verify each exits 0, and once `prove-a-refactor-keeps-behaviour` has landed, `mix gatehouse.behaviour --base main` names no changed function outside `Gatehouse.Git`. {no-behavior: gate runs} {tokens: 10000} {tier: gate}
