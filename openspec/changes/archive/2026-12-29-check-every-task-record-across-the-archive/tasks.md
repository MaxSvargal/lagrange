## 1. The records task (target: no dead record survives a week)

- [x] 1.1 Write `verification/FR-1398/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_records_test.exs`, with a temp OpenSpec tree holding an archived change. Red on the base: the task does not exist. Then add `mix gatehouse.openspec.records` over `TaskLedger.parse/1` with the archive lookup and the `removed_files:` setting (design D2, D3). Fault-injection plan: skip the archive lookup; S2's archived path is reported and fails. Second: read only open changes; S1 prints nothing and fails. {tokens: 20000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/task_records_test.exs test/gatehouse/open_spec/task_ledger_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex -- skip the archive lookup in present?/3
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_records_test.exs:56 -- "an archived change path and a removed file pass"

## 2. Gates

- [x] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate check-every-task-record-across-the-archive --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
