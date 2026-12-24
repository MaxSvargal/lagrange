## 1. Pin the behaviour first

- [ ] 1.1 Write `packages/lagrange_engine/test/lagrange/engine/roles/model/web_fetch_test.exs` on today's code: through `Roles.Model.complete/4` with the engine's fake harness, a role whose resolved profile grants `WebFetch` launches with `"WebFetch"` in `:tools` and `:max_turns` raised to the fetch turns; with `Harness.confine_egress/1` answering `:unavailable` it launches without `WebFetch` and a `:tool_withheld` run event names `"egress_proxy_not_running"`; a non-role subject launches with its options untouched. Verify: `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/roles` green. {tokens: 35000}
  Fault-injection plan: make `without_web_fetch/1` keep `"WebFetch"` in `:tools`; the unavailable case fails.

## 2. Move without changing

- [ ] 2.1 Move the session block into `Lagrange.Engine.Roles.Model.Session` by D1, with `resumable_session/1`, `sent_back_from/1` and `continues_plan?/1` left on `Roles.Model` as `@doc false` `defdelegate`s (D2), and point `Roles.PromptSections` at `Session`. Verify: `resume_role_session_test.exs`, `prompt_delta_test.exs`, `stage_continuation_count_test.exs` and `promoted/group_role_options_by_concern/grouped_options_test.exs` green unchanged, then the engine suite green. {tokens: 35000}
  Fault-injection plan: drop the role check from `Session.resumable/1` so any role's session is offered; "a stage of another role finished later is never resumed" fails.
- [ ] 2.2 Move the `WebFetch` block into `Lagrange.Engine.Roles.Model.WebFetch.apply/3` by D1. Verify: 1.1's test green unchanged, and `cd packages/lagrange_model_access && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/model_access/engine_harness_test.exs test/lagrange/model_access/api/platform_server_name_test.exs` green. {tokens: 25000}
  Fault-injection plan: skip `withheld/1` in `WebFetch.apply/3`; 1.1's event assertion fails.
  Oracle: `git diff --stat origin/main -- packages/lagrange_engine/test packages/lagrange_model_access/test` lists only `web_fetch_test.exs`.

## 3. Measure and gate

- [ ] 3.1 Record `wc -l` of `roles/model.ex`, `roles/model/session.ex` and `roles/model/web_fetch.ex` as `MEASURED` rows in this change's design.md. Verify: `roles/model.ex` is 680 lines or fewer, `git grep -n "Model\.\(resumable_session\|sent_back_from\|continues_plan?\)" -- packages/lagrange_engine/lib` finds no caller, `mix xref graph --sink lib/lagrange/engine/roles/model.ex --label compile` lists neither new file, and `mix gatehouse.api` reports `packages/lagrange_engine/api.snapshot` unchanged. {tokens: 10000}
- [ ] 3.2 Run `mix gatehouse.openspec.task_commit keep-the-model-role-to-its-call --ticked` and `openspec validate keep-the-model-role-to-its-call --strict`. Verify both exit 0. {no-behavior: gate runs} {tier: standard}
