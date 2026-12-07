## 1. The package, first version

- [ ] 1.1 Create the `visitor_sign_in` repository (MIT, docs, changelog). Write `accounts/FR-097/S1` and `S2` first as `VisitorSignIn.ProviderCase` in `test/visitor_sign_in/provider_contract_test.exs`, then add the behaviour (design D1). {tokens: 30000}
  Fault-injection: lib/visitor_sign_in/provider_case.ex -- the replay case left out of the suite
  Caught-by: test/visitor_sign_in/provider_contract_test.exs -- "accounts/FR-097/S1: an answer used twice"
- [ ] 1.2 Write `accounts/FR-098/S1` and `S2` first in `test/visitor_sign_in/mail_link_test.exs`, then add `MailLink` and its Ecto store. {tokens: 40000}
  Fault-injection: lib/visitor_sign_in/providers/mail_link.ex -- the token spent on GET
  Caught-by: test/visitor_sign_in/mail_link_test.exs -- "accounts/FR-098/S1: a mail scanner spends nothing"
- [ ] 1.3 Write `accounts/FR-101/S1` and `S2` and `accounts/FR-102/S1` and `S2` first, then add linking (design D3) and `VisitorSignIn.Session` (design D4). {tokens: 40000}
  Fault-injection: lib/visitor_sign_in/linking.ex -- an unverified email joins an account
  Caught-by: test/visitor_sign_in/linking_test.exs -- "accounts/FR-101/S1: an unverified email does not take an account"
  Fault-injection: lib/visitor_sign_in/session.ex -- the key derived from the platform secret, not the host's
  Caught-by: test/visitor_sign_in/session_test.exs -- "accounts/FR-102/S1: a cookie on another host"

## 2. Second version: Google and Telegram

- [ ] 2.1 Write `accounts/FR-099/S1` and `S2` first in `test/visitor_sign_in/google_test.exs`, then add `Google` over `assent` with credentials from a `:sign_in` connection. {tokens: 40000}
  Fault-injection: lib/visitor_sign_in/providers/google.ex -- the audience not compared
  Caught-by: test/visitor_sign_in/google_test.exs -- "accounts/FR-099/S1: a token for another client"
- [ ] 2.2 Write `accounts/FR-100/S1` first in `test/visitor_sign_in/telegram_test.exs`, then add `Telegram`. {tokens: 20000}
  Fault-injection: lib/visitor_sign_in/providers/telegram.ex -- `auth_date` not checked
  Caught-by: test/visitor_sign_in/telegram_test.exs -- "accounts/FR-100/S1: a stale or forged login"
- [ ] 2.3 Write `accounts/FR-102/S3` first in `packages/lagrange_kernel/test/lagrange/accounts/telegram_sign_in_test.exs`, then offer Telegram on the platform's sign-in as an AshAuthentication custom strategy over the package's provider. {tokens: 40000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/telegram_sign_in.ex -- the widget answer accepted without the provider's check
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/telegram_sign_in_test.exs -- "accounts/FR-102/S3: Telegram on the platform's sign-in"
