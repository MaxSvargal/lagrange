## 1. The event (`coding-loop/FR-1575`)

- [ ] 1.1 Write `coding-loop/FR-1575/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_event_tree_test.exs` over a fixture mirror; all are red on the base, whose event holds one tip. Then write the three fields and the drift in the lander's event writer. Fault-injection plan: write the pushed commit as `main=` (caught by S2); skip the read after the push (caught by S2); compare whole trees including approval paths (caught by S1). {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/land_event_tree_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate name-the-gated-tree-in-a-landed-event --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
