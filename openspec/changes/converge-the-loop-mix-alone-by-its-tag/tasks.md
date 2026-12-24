## 1. The tag (`deployment/FR-2237`)

- [ ] 1.1 Write `deployment/FR-2237/S1` and `S2` in `packages/lagrange_host/test/host_converge_tags_test.exs` beside the `lane_gate` listing test; then tag `loop_mix` the tasks of `nobuild.yml` and `health.yml` (and their `import_tasks` entries in `main.yml`). {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/health.yml -- drop the tag from the health service and timer task; packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml -- tag the lane gate entry `loop_mix`.
  Caught-by: packages/lagrange_host/test/host_converge_tags_test.exs -- `deployment/FR-2237/S1` (the health task is missing; the lane gate entry is listed).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_converge_tags_test.exs --include local_play` green.

## 2. Gates and the host

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate converge-the-loop-mix-alone-by-its-tag --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
- [ ] 2.2 {needs: person} {no-behavior: a measurement} After landing, run `mix host.converge 217 --tags loop_mix --check` and record its wall time in the change's `## Evidence`. Verify it is under 90 s. {after: 1.1} {tokens: 3000} {tier: standard}
