## 1. One flow

- [x] 1.1 Write a characterization test in `packages/lagrange_web_kit/test/lagrange_web/live/passkeys_live_test.exs`, seeding a person's passkey: `#passkeys-add` pushes `passkey:create`; `passkey:failed` with `InvalidStateError` puts "No passkey was added: this device already has one here." in `#passkeys-status`; a rename says "Renamed to …"; remove then confirm says "Removed …" and drops the row; `passkey:unsupported` shows `#passkeys-unsupported`. It passes today. Then add `LagrangeWeb.Passkeys` and `LagrangeWeb.Passkeys.Backend`, and move the person's page onto them with an `Lagrange.Accounts` backend. Verify `cd packages/lagrange_web_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_web/live/passkeys_live_test.exs`. {no-behavior: the person's page keeps its words, ids and markup} {tokens: 45000}
- [x] 1.2 Move the operator's page onto `LagrangeWeb.Passkeys` with a `Lagrange.Operators` backend, keeping the step-up clauses for `add` and `confirm_remove` ahead of the delegation and the last-way-in words in its `words/1`. `packages/lagrange_admin_kit/test/lagrange_admin_web/live/passkeys_live_test.exs` pins it first. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/passkeys_live_test.exs`. {no-behavior: the operator's page keeps its words, ids and step-up} {tokens: 35000}
  Deviation: a remove refused as the operator's last way in answers `{:not_removed, {:last_way_in, name}}` in place of the proposal's `{:not_removed, error}`, because the flow clears `confirming` before the page can read the passkey's name.

## 2. The browser's reason for the operator

- [x] 2.1 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/live/passkeys_live_test.exs`: `passkey:failed` with `InvalidStateError` puts "No passkey was added: this device already has one here." in `#operator-passkeys-status`, and with `NotAllowedError` "No passkey was added: the prompt was closed.". It is red because the operator's page says "Try again, or use another device." for every failure. Then give the operator page's `words/1` the person's page's reasons for `{:failed, browser_error}`. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/passkeys_live_test.exs`. {tokens: 20000}
  Fault-injection: ran the new test while every `{:failed, _}` still mapped to the old sentence "No passkey was added. Try again, or use another device."; result 6/7 passed, the new test failed at the `InvalidStateError` assertion (the `NotAllowedError` assertion in the same test was not reached). With the reasons in `words/1` it passes (7 passed).
  Caught-by: `packages/lagrange_admin_kit/test/lagrange_admin_web/live/passkeys_live_test.exs`.

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.task_commit manage-passkeys-through-one-web-kit-module --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
