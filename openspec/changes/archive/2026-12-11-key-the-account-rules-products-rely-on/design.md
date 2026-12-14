## Context

A product that drops its own account rule for the platform's points its requirement at the platform's scenario key, and `mix openspec.check` follows the key to a test. RESHER's mapping of 2026-11-06 found the keys missing for five stated requirements and four tested behaviours, and one limit a product cannot set.

Facts read on `main` (c30956dd0):

- No test in the repository carries a scenario key of `accounts/FR-047`, `FR-049`, `FR-050`, `FR-052` or `FR-053` (`git grep`).
- `membership_test.exs` asserts the `:membership_withdrawn` broadcast under a subject tag; no test drives a live page through it.
- `invitation_test.exs:230` tests "an address that already has an account gains a membership, not a second account" under a subject tag. `Organization`'s `invite_member` returns `{:error, :already_member}` and `{:error, :already_invited}`; no test covers the first.
- `password_reset_test.exs` tests the same answer and no mail for an unregistered address, a blank address and the mailed link, under subject tags and `# guards: BUG-038`. `accounts/FR-036/S3` keys the same answer only while the provider is limited.
- `User`'s `resettable` block sets no lifetime, so the reset token lives AshAuthentication's default three days; AshAuthentication revokes the token after a successful reset.
- `SendInvitationEmail` escapes the inviter and the organization with `MailLayout.escape`; `mail_layout_test.exs` tests the layout's own escaping, not the invitation's.
- `LagrangeWeb.Auth.Throttle` fixes the sign-in tiers in `@tiers`, the per-address one at 50 an hour; a remembered browser skips it.
- The product declaration's `sign_in` section has `methods` and `registration`, read through `Lagrange.Config.product_fact/2`.

## Goals / Non-Goals

Goals: every account rule a product relies on is a requirement with a keyed test, and the per-address sign-in limit is the product's. Non-goals are in the proposal.

## Decisions

### D1. Key before writing

Each scenario is keyed on an existing test when that test already fails for the scenario's fault; otherwise a test is written. A keyed test gains `@tag scenario:` and keeps its subject tag. Alternative: always write a new test per scenario. Rejected: two tests of one behaviour drift apart, and the older one stops being read.

### D2. New requirements state today's behaviour

`accounts/FR-078` to `FR-081` describe what the code does now, so they need no implementation, only keys. The reset link's three days are stated as they are; changing them is a separate decision (proposal Non-Goals).

### D3. One option, one tier

`sign_in` gains `address_limit`, a keyword list `[attempts: pos_integer, minutes: 1..60]`. When set, it replaces the sign-in `{:address, @hour, 50}` tier; the pair and client tiers and the reset and registration tiers stay. The minutes are bounded by the hour so `accounts/FR-049`'s ceiling holds by construction, and the declaration refuses a value outside the bounds at compile time. The remembered browser keeps skipping the per-address tier. Alternative: let a product replace the whole table. Rejected: the other tiers protect the platform's shared mail and sign-in path, which no product should loosen.

## Enforcement

- Each keyed scenario by its test and `mix openspec.check`.
- `accounts/FR-082` by a web-kit test with a declared limit and a declaration test for the bounds.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| Existing subject-tagged tests | Reused and keyed (D1). |
| `LagrangeWeb.Auth.Throttle` tiers and its remembered browser | Reused; one tier read from the declaration. |
| `Lagrange.Config.product_fact/2` | Reused for the option. |
| The `sign_in` declaration section | Reused; one option. |

## Risks / Trade-offs

- [A product declares a stricter limit and its own staff are held back] → The remembered browser is exempt, and a proved password clears the address's counts, as `accounts/FR-049` says.
- [A scenario keyed on a test that does not catch its fault] → Each task names the fault its test must catch.

## Migration Plan

No data. Lagrange first; products take it through `mix lagrange.upgrade`. Rollback is a revert.

## Open Questions

None blocking.
