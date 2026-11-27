## 1. One flow

- [ ] 1.1 Write a characterization test in `packages/lagrange_web_kit/test/lagrange_web/live/passkeys_live_test.exs`, seeding a person's passkey: `#passkeys-add` pushes `passkey:create`; `passkey:failed` with `InvalidStateError` puts "No passkey was added: this device already has one here." in `#passkeys-status`; a rename says "Renamed to …"; remove then confirm says "Removed …" and drops the row; `passkey:unsupported` shows `#passkeys-unsupported`. It passes today. Then add `LagrangeWeb.Passkeys` and `LagrangeWeb.Passkeys.Backend`, and move the person's page onto them with an `Lagrange.Accounts` backend. Verify `cd packages/lagrange_web_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_web/live/passkeys_live_test.exs`. {no-behavior: the person's page keeps its words, ids and markup} {tokens: 45000}
- [ ] 1.2 Move the operator's page onto `LagrangeWeb.Passkeys` with a `Lagrange.Operators` backend, keeping the step-up clauses for `add` and `confirm_remove` ahead of the delegation and the last-way-in words in its `words/1`. `packages/lagrange_admin_kit/test/lagrange_admin_web/live/passkeys_live_test.exs` pins it first. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/passkeys_live_test.exs`. {no-behavior: the operator's page keeps its words, ids and step-up} {tokens: 35000}

## 2. The browser's reason for the operator

- [ ] 2.1 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/live/passkeys_live_test.exs`: `passkey:failed` with `InvalidStateError` puts "No passkey was added: this device already has one here." in `#operator-passkeys-status`, and with `NotAllowedError` "No passkey was added: the prompt was closed.". It is red because the operator's page says "Try again, or use another device." for every failure. Then give the operator page's `words/1` the person's page's reasons for `{:failed, browser_error}`. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/passkeys_live_test.exs`. {tokens: 20000}
  Fault-injection plan: map every `{:failed, _}` to the old sentence; both cases fail.
  Caught-by: `packages/lagrange_admin_kit/test/lagrange_admin_web/live/passkeys_live_test.exs`.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.task_commit manage-passkeys-through-one-web-kit-module --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
