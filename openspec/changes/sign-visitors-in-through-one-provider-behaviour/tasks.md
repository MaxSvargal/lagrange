## 1. The package, first version

- [x] 1.1 Create the `visitor_sign_in` repository (MIT, docs, changelog). Write `accounts/FR-097/S1` and `S2` first as `VisitorSignIn.ProviderCase` in `test/visitor_sign_in/provider_contract_test.exs`, then add the behaviour (design D1). {tokens: 30000}
  Verify: In `packages/visitor_sign_in` (MIT, its history kept by a subtree merge): `mix test test/visitor_sign_in/provider_contract_test.exs` green (S1, S2); commit c55c9a9.
  Fault-injection: packages/visitor_sign_in/lib/visitor_sign_in/provider_case.ex -- the replay case left out of the suite
  Caught-by: packages/visitor_sign_in/test/visitor_sign_in/provider_contract_test.exs -- "a provider that takes an answer twice fails the suite" (with the replay case left out, the S1 test itself is not generated; the meta test over `violations/3` fails)
- [x] 1.2 Write `accounts/FR-098/S1` and `S2` first in `test/visitor_sign_in/mail_link_test.exs`, then add `MailLink` and its Ecto store. {tokens: 40000}
  Verify: In `packages/visitor_sign_in` (MIT, its history kept by a subtree merge): `mix test test/visitor_sign_in/mail_link_test.exs test/visitor_sign_in/store_test.exs` green, the Ecto store with `DATABASE_URL` set; commit b943e7d.
  Fault-injection: packages/visitor_sign_in/lib/visitor_sign_in/providers/mail_link.ex -- the token spent on GET
  Caught-by: packages/visitor_sign_in/test/visitor_sign_in/mail_link_test.exs -- "accounts/FR-098/S1: a mail scanner spends nothing"
- [x] 1.3 Write `accounts/FR-101/S1` and `S2` and `accounts/FR-102/S1` and `S2` first, then add linking (design D3) and `VisitorSignIn.Session` (design D4). {tokens: 40000}
  Verify: In `packages/visitor_sign_in` (MIT, its history kept by a subtree merge): `mix test test/visitor_sign_in/linking_test.exs test/visitor_sign_in/session_test.exs` green; commit 49906de.
  Fault-injection: packages/visitor_sign_in/lib/visitor_sign_in/linking.ex -- an unverified email joins an account
  Caught-by: packages/visitor_sign_in/test/visitor_sign_in/linking_test.exs -- "accounts/FR-101/S1: an unverified email does not take an account"
  Fault-injection: packages/visitor_sign_in/lib/visitor_sign_in/session.ex -- the key derived from the platform secret, not the host's
  Caught-by: packages/visitor_sign_in/test/visitor_sign_in/session_test.exs -- "accounts/FR-102/S1: a cookie on another host"

## 2. Second version: Google and Telegram

- [x] 2.1 Write `accounts/FR-099/S1` and `S2` first in `test/visitor_sign_in/google_test.exs`, then add `Google` over `assent` with credentials from a `:sign_in` connection. {tokens: 40000}
  Verify: In `packages/visitor_sign_in` (MIT, its history kept by a subtree merge): `mix test test/visitor_sign_in/google_test.exs` green (S1, S2, the contract suite); commit d6f42f2. Credentials come from the context's `settings.client_id` and `secrets.client_secret`, which a `:sign_in` connection supplies.
  Fault-injection: packages/visitor_sign_in/lib/visitor_sign_in/providers/google.ex -- the audience not compared
  Caught-by: packages/visitor_sign_in/test/visitor_sign_in/google_test.exs -- "accounts/FR-099/S1: a token for another client"
- [x] 2.2 Write `accounts/FR-100/S1` first in `test/visitor_sign_in/telegram_test.exs`, then add `Telegram`. {tokens: 20000}
  Verify: In `packages/visitor_sign_in` (MIT, its history kept by a subtree merge): `mix test test/visitor_sign_in/telegram_test.exs` green (S1, the contract suite with a 24-hour time); commit 5178fd3.
  Fault-injection: packages/visitor_sign_in/lib/visitor_sign_in/providers/telegram.ex -- `auth_date` not checked
  Caught-by: packages/visitor_sign_in/test/visitor_sign_in/telegram_test.exs -- "accounts/FR-100/S1: a stale or forged login"
- [ ] 2.3 Write `accounts/FR-102/S3` first in `packages/lagrange_kernel/test/lagrange/accounts/telegram_sign_in_test.exs`, then offer Telegram on the platform's sign-in as an AshAuthentication custom strategy over the package's provider. {tokens: 40000}
  Blocked: the kernel cannot take `visitor_sign_in` yet. The package lives only in a local repository with no remote (the lane was told to create none), so a `path:` dependency from `packages/lagrange_kernel` resolves on this machine alone: other worktrees (a different relative path), the loops and the CI on 217 cannot fetch it, and `deps_own` and the lock check would fail there. A second open point: a connection belongs to an organization and the platform has none of its own, so "the platform's active `:sign_in` Telegram connection" needs an owner. Options: (a) publish the repository (GitHub, mirrored to 217) and take it as a git dependency, with the connection's organization named in `config :lagrange_kernel, Lagrange.Accounts.TelegramSignIn, tenant_id:`, and the person found through their linked Telegram `MessengerLink` (the widget's `id` is their private chat's address); (b) keep the platform's own bot token (`TELEGRAM_BOT_TOKEN`) for sign-in and amend the spec. Recommended: (a).
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/telegram_sign_in.ex -- the widget answer accepted without the provider's check
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/telegram_sign_in_test.exs -- "accounts/FR-102/S3: Telegram on the platform's sign-in"
