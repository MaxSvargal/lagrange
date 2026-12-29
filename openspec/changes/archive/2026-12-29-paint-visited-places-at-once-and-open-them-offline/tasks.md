## 1. The draft

- [x] 1.1 {no-behavior: proposal, spec delta, design and tasks; no code} Write the draft `paint-visited-places-at-once-and-open-them-offline` with `web-shell/FR-1955` to `FR-1960`. Verify: `mix openspec.check` names nothing in it. {tier: standard} {tokens: 30000}

## 2. Snapshots and their invalidation (`web-shell/FR-1956`, `FR-1957`, `FR-1960/S1`, `S2`)

- [x] 2.1 Test first: `packages/live_optimistic/assets/js/snapshots.test.js` (`FR-1956/S1`, `S2`, `FR-1957/S1`, `S2`, `FR-1960/S1`, `S2`) over an in-memory backend, run per scenario by `packages/live_optimistic/test/live_optimistic/js_test.exs`. Then `assets/js/snapshots.js` (D2, D3). Verify: `cd packages/live_optimistic && node --test assets/js/*.test.js`. {tier: standard} {tokens: 40000}
  Fault-injection: packages/live_optimistic/assets/js/snapshots.js:34 -- evict nothing past the limit (`slice(0, 0)`)
  Caught-by: packages/live_optimistic/assets/js/snapshots.test.js:34 -- "web-shell/FR-1956/S2 the least recently visited location leaves past the limit" fails
  Fault-injection: packages/live_optimistic/assets/js/snapshots.js:40 -- drop only on `all`, ignoring the records
  Caught-by: packages/live_optimistic/assets/js/snapshots.test.js:42 -- "web-shell/FR-1957/S1 a changed record drops the snapshots naming it" fails
  Fault-injection: packages/live_optimistic/assets/js/snapshots.js:9 -- move the stamp without clearing the rows
  Caught-by: packages/live_optimistic/assets/js/snapshots.test.js:68 -- "web-shell/FR-1960/S1 another tenant reads nothing of the first" fails, and FR-1957/S2
  Fault-injection: packages/live_optimistic/assets/js/snapshots.js:17 -- read every row, not only the stamp's prefix
  Caught-by: packages/live_optimistic/assets/js/snapshots.test.js:78 -- "web-shell/FR-1960/S1 a row of another scope left in storage is never read" fails
  Fault-injection: packages/live_optimistic/assets/js/snapshots.js:30 -- write without checking the stored stamp
  Caught-by: packages/live_optimistic/assets/js/snapshots.test.js:89 -- "web-shell/FR-1960/S1 a tab still on the old scope stores nothing" fails, and FR-1960/S2

## 3. The shell, the worker and the outbox (`web-shell/FR-1955`, `FR-1958`, `FR-1959`, `FR-1960/S3`)

- [x] 3.1 Test first: `packages/live_optimistic/assets/js/outbox.test.js` (`FR-1959/S1`, `S2`), `test/live_optimistic/service_worker_test.exs` (`FR-1958/S3`), the `:offline` attribute in `test/live_optimistic_test.exs` (`FR-1959/S3`). Then `assets/js/outbox.js`, the hook's queue, replay and refusal reason (D7, D8), `assets/js/shell.js` (D4 to D6), `assets/js/sw.js` and `lib/live_optimistic/service_worker.ex`. Verify: `cd packages/live_optimistic && MIX_DEPS_PATH="$PWD/../../deps" mix test test/live_optimistic_test.exs test/live_optimistic/service_worker_test.exs test/live_optimistic/js_test.exs`. {tier: deep} {tokens: 90000}
  Fault-injection: packages/live_optimistic/assets/js/outbox.js:12 -- send without awaiting the previous reply
  Caught-by: packages/live_optimistic/assets/js/outbox.test.js:11 -- "web-shell/FR-1959/S1 queued presses replay in order, each after the previous reply" fails, and FR-1959/S2
  Fault-injection: packages/live_optimistic/lib/live_optimistic/service_worker.ex:24 -- send `x-unused` in place of `service-worker-allowed`
  Caught-by: packages/live_optimistic/test/live_optimistic/service_worker_test.exs:9 -- "the worker is served with its scope header and other paths pass on" fails
  Fault-injection: packages/live_optimistic/assets/js/hook.js:198 -- leave `optimistic_key` out of a queued press
  Caught-by: packages/live_optimistic/bench/paint.mjs:212 -- "web-shell/FR-1959/S1 a queued press replays with its key" fails
  Fault-injection: packages/live_optimistic/assets/js/hook.js:170 -- decline every offline press
  Caught-by: packages/live_optimistic/bench/paint.mjs:203 -- "web-shell/FR-1959 an offline press is drawn pending and queued" fails, and FR-1959/S1, S2

## 4. The browser bench (`web-shell/FR-1955`, `FR-1958/S1`, `S2`, `FR-1960/S2`, `S3`)

- [x] 4.1 Add `packages/live_optimistic/bench/harness.html`, `harness.js` and `paint.mjs` (Chromium over CDP, no dependency), run by `test/live_optimistic/paint_bench_test.exs` under `:benchmark` (`LAGRANGE_BENCHMARK=1`). Record the timings in design.md's Measurement. Verify: `cd packages/live_optimistic && node bench/paint.mjs` exits 0. {tier: standard} {tokens: 60000}
  Fault-injection: packages/live_optimistic/assets/js/shell.js:144 -- never insert the painted snapshot
  Caught-by: packages/live_optimistic/bench/paint.mjs:272 -- "the bench ran to its end" fails with "no navigation was painted"
  Fault-injection: packages/live_optimistic/assets/js/snapshots.js:65 -- keep a sensitive element's content
  Caught-by: packages/live_optimistic/bench/paint.mjs:174 -- "web-shell/FR-1960/S3 a sensitive field never reaches storage" fails naming `IBAN DE00`

- [x] 4.2 {no-behavior: README, usage rules, CHANGELOG and package description} Document the shell, its attributes, the invalidation event, the plug and `install()`. Verify: the README's snippets name only attributes the code reads. {tier: mechanical} {tokens: 10000}

## 5. Gates

- [x] 5.1 {no-behavior: gate runs} Run `mix openspec.check` and the lane's precommit (`lagrange-lane-run lagrange precommit --wait 7000`). Verify each exits 0. {tier: gate} {tokens: 8000}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
