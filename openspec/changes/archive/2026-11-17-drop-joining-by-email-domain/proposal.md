## Why

Axonn's organization settings no longer offer joining an organization by
a verified email domain, and no other product uses it. The kernel still
carried the claim resource, its DNS verification, the join exclusions
and a join route, all reachable by nobody. Commit 92d3311c7 removed that
code and dropped its table; the requirements still described it.

## What Changes

- Remove `accounts/FR-013` (email-domain claims).
- `accounts/FR-016`: an arrival with no membership always founds a
  Default organization; the domain-join exception is gone.
- `accounts/FR-024`, `accounts/FR-056`, `accounts/FR-058`,
  `operators/FR-001`, `tenancy/FR-015`: drop the email-domain claim and
  the domain join from their lists.
- `platform/FR-034`, `platform/FR-083`: drop the email-domain example
  and the `_axonn-join` label.
- `accounts/FR-016/S4`, `platform/FR-034/S2` and `platform/FR-083/S3`
  keep their titles, since archive matches scenarios by title, and now
  state that the domain join is absent.

## Impact

`Lagrange.Accounts.DomainJoining`, `EmailDomainClaim`, the join route and
`email_domain_claims` are gone (Breaking in the kernel CHANGELOG, with an
upgrade step). Products that linked to the join route lose it.
