## 1. A resume takes any account (`coding-loop/FR-1910`)

- [ ] 1.1 Write `coding-loop/FR-1910/S1` and `coding-loop/FR-1910/S2` first in `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`; both are red on the base, where the resume waits for `two` and for `dev2`. Then delete `candidates/2`, `holds?/2` and `record/2` from `Lagrange.Loop.Accounts` and drop the own-account condition of `resume/3`. Fault-injection plan: keep the pin for a session file under a held account (caught by FR-1910/S1, which refutes the wait); keep the `sessions/` marker lookup (caught by FR-1910/S2, the resumed line runs through sudo); resume a refused session only on its own account (caught by `coding-loop/FR-013/S6` in the same file, whose second turn must carry the refused session). {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/accounts_test.exs` green (run on 178).

## 2. A turn opens its session (`coding-loop/FR-1911`)

- [ ] 2.1 Write `coding-loop/FR-1911/S1` first in `packages/lagrange_loop/test/lagrange/loop/session_store_test.exs`; it is red on the base, where the transcript stays 0600. Then add `share/2` to `Lagrange.Loop.Agent.Cli`, run before and after each turn as the turn's uid. Fault-injection plan: run the step only before the turn (caught by FR-1911/S1, the transcript the turn wrote stays 0600); open a plain `projects` too (caught by the second test of FR-1911/S1); compute the slug without replacing `/` (caught by FR-1911/S1, the directory is not the CLI's). {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/session_store_test.exs test/lagrange/loop/build_per_account_test.exs` green (run on 178).

## 3. The role's session store (`deployment/FR-1672`)

- [ ] 3.1 Write `deployment/FR-1672/S1` first in `packages/lagrange_host/test/loop_host_session_store_test.exs`; it is red on the base, which has no helper. Then add `files/lagrange-session-store`, `tasks/sessions.yml`, its include in `tasks/account.yml` and `lagrange_loop_session_store_helper` in `defaults/main.yml`. Fault-injection plan: move the old directory instead of copying it (caught by FR-1672/S1, `projects.before-store` must hold the transcript); skip the group opening (caught by FR-1672/S1, the 0060 bits); relink every run (caught by FR-1672/S1, the second run must print nothing). {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_session_store_test.exs` green (run on 178).

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000}
