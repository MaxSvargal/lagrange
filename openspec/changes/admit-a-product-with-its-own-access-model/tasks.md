## 1. Port

- [x] 1.1 Add the authority behaviour (`allow?/4`, `granted/3`) and an `authority` option in the product declaration's `identity` section, typed `{:behaviour, Lagrange.Accounts.Authority}`; verify `accounts/FR-056/S2`; oracle: a product without the option compiles and every member still invites.
  Fault-injection: `Authority.allow?/4` refuses when no authority is named.
  Caught-by: product_authority_test.exs "with no authority named, any member invites".
- [x] 1.2 Add the wrapping policy check over `ActorIsOrganizationMember`, `ActorIsMemberOfMembershipsOrganization` and `ActorIsMemberOfClaimsOrganization`, with the own-membership exemption on `:withdraw`; verify `accounts/FR-056/S1` and `S3`; oracle: an authority answering `false` for `:invite` refuses through `Ash.create/2`.
  Fault-injection: the own-membership exemption in `ProductAllows` never matches.
  Caught-by: product_authority_test.exs "a member refused every withdrawal still leaves, and cannot withdraw another".
- [x] 1.3 Put the check on `Invitation` (`:invite`, `:pending_for_tenant`), `Membership` (`:withdraw`, `:roster_for_tenant`), `EmailDomainClaim` (`:claim`, `:for_tenant`, `:set_joining`, `:release`), `Event` and the fellow-member read on `User`; verify `accounts/FR-056/S1` over each action; oracle: removing the check from one resource fails its row.
  Fault-injection: the `ProductAllows` wrap removed from `EmailDomainClaim`'s policies.
  Caught-by: product_authority_test.exs "a member the authority refuses is not admitted to the organization's side" (`:for_tenant` row).
- [x] 1.4 Fail closed: raise, exit and a non-`true` answer each refuse with a field-free error and an operator log line; verify `accounts/FR-057/S1`.
  Fault-injection: a raising authority is read as `true`.
  Caught-by: product_authority_test.exs "a raising authority refuses the withdrawal and the log names it".

## 2. Grants

- [x] 2.1 Add the grant change to organization creation, `Invitation` `:accept` and `Lagrange.Accounts.DomainJoining.join/2`, inside each transaction; verify `accounts/FR-058/S1`; oracle: a failing callback leaves no membership row.
  Fault-injection: `TellAuthority` removed from `Membership` `:grant`.
  Caught-by: product_authority_grant_test.exs, both tests.

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate admit-a-product-with-its-own-access-model --strict`.
  Both pass; package_tests warns that two tests hold `accounts/FR-056/S1` (the second is the other-tenant refusal).
