## 1. The rule and its check

- [x] 1.1 Write `deployment/FR-444/S1` and `S3` first in `packages/lagrange_host/test/role_include_tags_test.exs`, S1 over a fixture roles directory under the test's tmp dir and S3 as a local play through `LagrangeHost.LoopHostCase` with `--tags fixture` (design D3); S1 is red on the base, where `untagged_includes/1` does not exist. Then add `LagrangeHost.Playbook.untagged_includes/1` by design D2. Oracle: a walk that reads only top-level tasks misses an include inside a `block` (S1 has one there); a walk that ignores `roles.exs` passes an `apply:` naming another role's tag. {tokens: 60000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/role_include_tags_test.exs` green, S1 red on the base.
  Verify line: not run in this lane (operator no-check mode); the orchestrator runs `role_include_tags_test.exs`.
  Fault-injection: planned (walk top-level tasks only; ignore `roles.exs` tags), not run.
  Caught-by: S1 of `role_include_tags_test.exs` (lines 8 and 2 of the fixture), expected.

## 2. The shipped includes and the steward check

- [x] 2.1 After 1.1, write `deployment/FR-444/S2` in the same file (red on the base with 26 findings), then add `apply: tags:` with the role's tag to each of the 26 includes the test names, in `lagrange_host` and `lagrange_hosting`. Oracle: S2 lists each include left out by file and line. {tokens: 40000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/role_include_tags_test.exs test/loop_host_steward_test.exs` green; `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test` green.
  Verify line: `role_include_tags_test.exs` S1 and S2 green (run by the edit hook), with `loop_host_session_store_test.exs`, `loop_serve_edge_test.exs`, `host_plays_test.exs`, `role_scope_test.exs` and `apparmor_foreign_test.exs` green; S3, the steward suite and the `lagrange_hosting` suite not run (no-check mode). The walk found 43 of 54 includes without their role's tag on this base.
  Fault-injection: planned (leave one include without `apply:`), not run.
  Caught-by: S2, which names the file and line, expected.
- [x] 2.2 After 2.1, write `deployment/FR-445/S1` and `S2` first in `packages/lagrange_host/test/loop_host_steward_test.exs` (a new `describe` whose play imports the role's steward include and check with `tags: [loop_host]` and runs `--tags loop_host`; S1 holds the include without `apply:` through a fixture copy of `main.yml`'s steward lines), then add the `stat` and `assert` of design D4 to `roles/loop_host/tasks/main.yml`. The existing case "a mirror without main leaves no checkout and is named" stays green unchanged. Oracle: an assert on the checkout alone fails that existing case; an assert placed inside `steward.yml` is skipped with it and passes S1. {tokens: 50000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_steward_test.exs` green, S1 red on the base.
  Verify line: not run in this lane (operator no-check mode, `:local_play`); the orchestrator runs `loop_host_steward_test.exs`.
  Fault-injection: planned (assert on the checkout alone; the assert inside `steward.yml`), not run.
  Caught-by: "a mirror without main leaves no checkout and is named" and S1, expected.

## 3. Figures and gates

- [ ] 3.1 Before 2.1 lands, record the count of shipped includes without `apply: tags:` (26 of 41 at `b335cd8f8`) and, on the dev server, the time of the steward's last pass and the tags of the last converge, under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the commands are written here. {tokens: 10000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate carry-a-roles-tags-into-its-included-tasks --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
