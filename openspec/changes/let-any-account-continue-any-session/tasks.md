## 1. A resume takes any account (`coding-loop/FR-1910`)

- [ ] 1.1 Write `coding-loop/FR-1910/S1` and `coding-loop/FR-1910/S2` first in `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`; both are red on the base, where the resume waits for `two` and for `dev2`. Then delete `candidates/2`, `holds?/2` and `record/2` from `Lagrange.Loop.Accounts` and drop the own-account condition of `resume/3`. Fault-injection plan: keep the pin for a session file under a held account (caught by FR-1910/S1, which refutes the wait); keep the `sessions/` marker lookup (caught by FR-1910/S2, the resumed line runs through sudo); resume a refused session only on its own account (caught by `coding-loop/FR-013/S6` in the same file, whose second turn must carry the refused session). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/accounts_test.exs` green (run on 178).

## 2. A loop turn keeps its session in the store (`coding-loop/FR-1911`)

- [ ] 2.1 Write `coding-loop/FR-1911/S1` first in `packages/lagrange_loop/test/lagrange/loop/session_store_test.exs` and `coding-loop/FR-1911/S2` in `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`; both are red on the base, which has no store. Then add `sessions/2` to `Lagrange.Loop.Accounts` and `share/3` with its before and after phases to `Lagrange.Loop.Agent.Cli`. Fault-injection plan: link before moving a real directory (caught by FR-1911/S1, the older transcript must be in the store); move over an entry the store holds (caught by FR-1911/S1, the `left:` test keeps the real `memory`); open modes only before the turn (caught by FR-1911/S1, the transcript the turn wrote must be group-writable); give the store to any cwd (caught by FR-1911/S2, the outside cwd gets none). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/session_store_test.exs test/lagrange/loop/accounts_test.exs test/lagrange/loop/build_per_account_test.exs` green (run on 178).

## 3. The role's session store (`deployment/FR-1672`)

- [ ] 3.1 Write `deployment/FR-1672/S1` first in `packages/lagrange_host/test/loop_host_session_store_test.exs`; it is red on the base, which has no `tasks/sessions.yml`. Then add `tasks/sessions.yml` and its include in `tasks/account.yml`. Fault-injection plan: link an account's `projects` from the role (caught by FR-1672/S1, which refutes `projects` and links in the task); make the store 0755 (caught by FR-1672/S1, the mode). {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_session_store_test.exs` green (run on 178).

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000} {tier: standard}
