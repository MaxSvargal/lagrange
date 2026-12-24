## 1. The rehearsal

- [ ] 1.1 Write `coding-loop/FR-2113/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/approval_rehearsal_test.exs` with a `fake-claude` script on the path, as `packages/lagrange_loop/test/lagrange/loop/rehearsal_once_test.exs` writes one, and fixture changes; S1 is red on the base, where `--approval` is unknown. Then add `--approval` to `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex`: the readiness call, the plan, the one judging turn on the first startable task, the scratch worktree and the record. Fault-injection plan: hash only `tasks.md` (caught by `coding-loop/FR-2114/S2` once 2.1 lands, and by S1's hash assertion); keep the scratch worktree (caught by S1). {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/approval_rehearsal_test.exs` green.

## 2. The approval

- [ ] 2.1 {after: 1.1} Write `coding-loop/FR-2114/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_rehearsal_test.exs` with a fake record reader; S2 is red on the base. Then add the `approval_record:` setting and the two refusals to `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex`, and set the loop's reader in `.gatehouse.exs`. Fault-injection plan: compare a stale hash as current (caught by S2); accept `not_doable` (caught by S3). {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/approve_rehearsal_test.exs test/gatehouse/open_spec/approve_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 {no-behavior: a measurement} After 2.1, rehearse five drafts of this repository and record each verdict, the tokens and the wall time as `MEASURED <date>` in `docs/agents/measurements.md`. Verify: the five rows and the command are written there. {tokens: 20000} {tier: standard}
- [ ] 3.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate rehearse-a-change-before-it-is-approved --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
