## 1. The session record (`coding-loop/FR-1884`)

- [ ] 1.1 Write `coding-loop/FR-1884/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/sessions_test.exs`; red on the base, which has no `Lagrange.Loop.Sessions`. Then `sessions.ex` (design D1), the record call in `Accounts`, and the `sessions` and `sessions add` verbs of `mix lagrange.loop` with their MCP tool line. {tier: standard}
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/sessions_test.exs --max-cases 2`, on 178 through `step:affected`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/sessions.ex -- `add/1` drops the flags or the log path
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "an added lane session is listed with its fields"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the record call is removed, or records `running` for a refused turn
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "a refused slot turn is recorded as limited"

## 2. The resume (`coding-loop/FR-1885`, `coding-loop/FR-1886`)

- [ ] 2.1 Write `coding-loop/FR-1885/S1`, `S2` and `coding-loop/FR-1886/S1` to `S3` first in the same file, over a fake clock (`:now`), a fake zone offset (`:offset`), a fake log time (`:mtime`) and a fake runner (`:runner`), with no real agent CLI call; red on the base. Then the log reader, the marker and the resume step (design D2, D3, D5).
  Verify: the same command as 1.1, on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/sessions.ex -- the margin is not added, or the zone offset is ignored
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "a lane resumes after its reset, not before"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/sessions.ex -- the reader reads the whole log, not the part after the last marker
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "the old limit line is not read again after the marker"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/sessions.ex -- the resume count is not compared with `session_resumes`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "the resume count stops at the setting"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/sessions.ex -- the DONE or FAILED check is removed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "a finished session is never resumed"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/sessions.ex -- the account's hold is not read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "a held account waits for its hold"

- [ ] 2.2 Write `coding-loop/FR-1885/S3` first in the same file over a fake agent run; red on the base, where `LimitHold.guard/3` calls the same request again. Then the refused turn passed to the next call and the resume request in `Accounts.turn/3` (design D4). {tier: standard}
  Verify: the same command as 1.1, and `test/lagrange/loop/accounts_test.exs` and `test/lagrange/loop/limit_hold_test.exs` on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the next call keeps the original request
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "a refused slot turn is called again on its session"

## 3. The alerts (`coding-loop/FR-1887`)

- [ ] 3.1 Write `coding-loop/FR-1887/S1` and `S2` first in the same file; red on the base, where `HealthPass.run/2` has no session finding. Then `Sessions.findings/1` and the resume step in `HealthPass.run/2` (design D6). {tier: standard}
  Verify: the same command as 1.1, and `test/lagrange/loop/health_pass_test.exs` on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the session findings are not added
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "a waiting session is one alert until it resumes"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/sessions.ex -- a failed start is kept as `resumed`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs -- "a failed resume is an alert"

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 `step:affected` and `precommit` gates. Verify each exits 0, `loop.rehearsal` aside. {tokens: 10000} {tier: standard}
