## 1. The check-in command (`coding-loop/FR-2037`)

- [x] 1.1 Write `coding-loop/FR-2037/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/checkin_test.exs` with fixture loop records, fixture slot and seat locks (one holder a spawned process that is then ended), a bare fixture mirror, a temporary state directory and an injected clock and load reader; all three are red on the base, which has no `checkin`. Then add `packages/lagrange_loop/lib/lagrange/loop/checkin.ex` and its entry in `packages/lagrange_loop/lib/lagrange/loop/commands.ex`. Oracle: the `--json` sections, the cursor file and the lock files after the run. Fault-injection plan: keep no cursor (caught by S1's second call); judge a holder by its lock file instead of its pid (caught by S2); count stalled runs from their start time (caught by S3). {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/checkin_test.exs` green on 178; S1 to S3 pass.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/checkin.ex -- keep no cursor, judge a holder by its lock file, count stalled runs from their start time
  Caught-by: packages/lagrange_loop/test/lagrange/loop/checkin_test.exs -- S1 second call, S2 dead pid, S3 last event

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate check-in-the-orchestrator-in-one-command --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
