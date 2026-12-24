## 1. The early reader (target: no product keeps its own status regex)

- [ ] 1.1 Write `verification/FR-1397/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/early_status_test.exs`, running `elixir -e` with only the file required (`System.cmd/3`, no `-pa` to any dependency). Red on the base: the file does not exist. Then add `priv/openspec/status.exs` (design D1). Fault-injection plan: return `nil` for a missing file instead of `"draft"`; S1's third directory fails. {tokens: 12000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/early_status_test.exs` green.
- [ ] 1.2 Write `verification/FR-1397/S2` first in the same file with a temp OpenSpec tree. Then add `Gatehouse.OpenSpec.EarlyStatusAgreement` to the default checks (design D2). Fault-injection plan: compare only changes with `status: approved`; S2's folded status passes unreported and fails. {tokens: 15000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/early_status_test.exs test/gatehouse/open_spec/checks_test.exs` green.

## 2. Gates

- [ ] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate read-a-changes-status-before-dependencies-load --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
