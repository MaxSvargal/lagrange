## 1. The pool follows the profile and drops what a former row left (`coding-loop/FR-1895`, `coding-loop/FR-1892`)

- [ ] 1.1 Write `coding-loop/FR-1895/S1` and `coding-loop/FR-1892/S1` first in `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`; both are red on the base, where the pool keeps the start rows and nothing lifts a hold. Then add `HostProfile.current_accounts/1`, read it in `Accounts.pool/2`, add `AccountState.forget_unnamed/1` and `Accounts.forget_unnamed/1`, and call it from `Accounts.turn/3` and the run's start. Fault-injection plan: read `profile.accounts` instead of the file (caught by FR-1895/S1); drop holds on every directory, named or not (caught by FR-1892/S1, the hold on `one`); drop for a default-account pool too (caught by FR-1892/S1, its last assertion); log on every load (caught by FR-1892/S1, the second turn). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/accounts_test.exs` green (run on 178).

## 2. A user account's sign-in (`coding-loop/FR-1893`, `coding-loop/FR-1894`)

- [ ] 2.1 Write `coding-loop/FR-1893/S1` and `coding-loop/FR-1894/S1` first in `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`. FR-1893/S1 is red on the base, where a user account's check answers unknown. Then add the `:as` path to `Lagrange.Loop.Agent.Cli.auth_status/1`, call it from `Preflight.sign_ins/3`, and hold at the start only where `Accounts.signed_out_answer?/2` holds. Fault-injection plan: read the CLI's `loggedIn` output instead of its exit status (caught by FR-1893/S1, whose CLI prints signed in and exits 1); map a sudo refusal to not signed in (caught by FR-1893/S1, its refuse step); treat every `{:error, _}` of a user account as signed out (caught by FR-1894/S1, the not-found CLI). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/accounts_test.exs` green (run on 178).

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check`, `mix gatehouse.openspec.ids` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000} {tier: standard}
