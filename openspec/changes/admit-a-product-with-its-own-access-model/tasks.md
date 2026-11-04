## 1. Port

- [ ] 1.1 Add the authority behaviour (`allow?/4`, `granted/3`) and an `authority` option in the product declaration's `identity` section, with a verifier that the module implements the behaviour; verify `accounts/FR-056/S2`; oracle: a product without the option compiles and every member still invites.
- [ ] 1.2 Add the wrapping policy check over `ActorIsOrganizationMember`, `ActorIsMemberOfMembershipsOrganization` and `ActorIsMemberOfClaimsOrganization`, with the own-membership exemption on `:withdraw`; verify `accounts/FR-056/S1` and `S3`; oracle: an authority answering `false` for `:invite` refuses through `Ash.create/2`.
- [ ] 1.3 Put the check on `Invitation` (`:invite`, `:pending_for_tenant`), `Membership` (`:withdraw`, `:roster_for_tenant`), `EmailDomainClaim` (`:claim`, `:for_tenant`, `:set_joining`, `:release`), `Event` and the fellow-member read on `User`; verify `accounts/FR-056/S1` over each action; oracle: removing the check from one resource fails its row.
- [ ] 1.4 Fail closed: raise, exit, a time budget and a non-`true` answer each refuse with a field-free error and an operator log line; verify `accounts/FR-057/S1`.

## 2. Grants

- [ ] 2.1 Add the grant change to organization creation, `Invitation` `:accept` and `Lagrange.Accounts.DomainJoining.join/2`, inside each transaction; verify `accounts/FR-058/S1`; oracle: a failing callback leaves no membership row.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate admit-a-product-with-its-own-access-model --strict`.
