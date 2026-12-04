## 1. The green checks (`coding-loop/FR-1648`)

- [x] 1.1 Write `coding-loop/FR-1648/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_green_test.exs` over a bare fixture mirror (commits with set committer dates) and a fixture verdict stream; S1 and S3 are red on the base, where `findings/1` reads no mirror and no stream. Then add the two checks and the limits `green_age_hours: 24` and `green_reds: 2` to `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`. Fault-injection plan: age by author time (caught by S1, whose author dates are new); age without the ahead test (caught by S2); count the newest two rows of every repository together (caught by S3 with a green row of another repository between). {tokens: 45000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass_green_test.exs` green (run on 178); 5 tests, S1 to S4 green, run on the owner's Mac. The checks live in `packages/lagrange_loop/lib/lagrange/loop/health_pass/green.ex`, called from `findings/1`, with the limits in `@limits`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/green.ex:26 -- green aged by author time (`%at`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_green_test.exs:89 -- "a green eight days behind main is one alert naming its sha, age and count" (and :165)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/green.ex:25 -- the ahead test dropped (`ahead >= 0`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_green_test.exs:114 -- "an old green equal to main is never found on age"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/green.ex:62 -- the green-full rows of every repository grouped together
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_green_test.exs:122 -- "the two newest green-full rows of a repository red are one alert"

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate alert-when-green-stays-behind-main --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
