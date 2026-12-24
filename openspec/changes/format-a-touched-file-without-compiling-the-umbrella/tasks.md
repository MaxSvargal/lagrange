## 1. The format step (`verification/FR-1583`)

- [ ] 1.1 Write `verification/FR-1583/S1` to `S3` first in `packages/gatehouse/test/gatehouse/format_step_test.exs` over a fixture umbrella with a path-dep plugin and a counter on compiles; S1 is red on the base (the format compiles the plugin). Then route the format of a touched file on an agent host through the prebuilt build or the check host's lane-gate `format` verb, in `format-on-edit.sh` and in a `mix format` wrapper the plugin puts first on the agent's path. Fault-injection plan: compile when the prebuilt build is missing (caught by S3); use a build behind the lock without routing (caught by S2); write the check host's text to the wrong file (caught by S2). {tokens: 45000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/format_step_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate format-a-touched-file-without-compiling-the-umbrella --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
