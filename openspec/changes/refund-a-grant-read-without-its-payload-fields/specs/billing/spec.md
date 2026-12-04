## ADDED Requirements

### Requirement: `billing/FR-1953` - a grant read with a narrowed select is refunded

A refund of a credit grant SHALL reach the provider that took the payment
with the grant's amount and currency even when the grant was read without
those fields, so an operator's refund from a screen that lists a few fields
never fails.

#### Scenario: a grant read without its provider {#billing/FR-1953/S1}
- **GIVEN** a confirmed credit pack whose grant is read selecting only its id, tenant, credits left and refund time
- **WHEN** the operator refunds that grant
- **THEN** the grant's credits left are zero and the paying provider receives the refund with the payment's reference, amount and currency
