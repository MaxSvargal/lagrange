## ADDED Requirements

### Requirement: `platform/FR-240` - a page the plan marks for members sends a signed-out visitor to sign-in

A page whose plan entry says `"access": "members"` SHALL send a
signed-out visitor to `/sign-in`, in either render, and SHALL bring
them back to that page once they sign in. Sign-in, sign-up and every
page the plan does not mark for members SHALL stay open to a signed-out
visitor. A plan with a members' page SHALL have accounts.

#### Scenario: a visitor opens a members' page {#platform/FR-240/S1}
- **GIVEN** a generated application whose plan marks `/` for members and `/about` public
- **WHEN** a signed-out visitor opens `/`, and then signs in
- **THEN** the first response redirects to `/sign-in`, and after signing in the person lands on `/`

#### Scenario: open pages stay open {#platform/FR-240/S2}
- **GIVEN** the application of S1
- **WHEN** a signed-out visitor opens `/about`, `/sign-in` and `/sign-up`
- **THEN** each is served at its own address

#### Scenario: a live members' page {#platform/FR-240/S3}
- **GIVEN** the application of S1 with `/` rendered live
- **WHEN** a signed-out visitor mounts `/`
- **THEN** the mount redirects to `/sign-in`

#### Scenario: a members' page brings accounts {#platform/FR-240/S4}
- **GIVEN** a plan with no accounts item and no account-scoped entity, and one page marked for members
- **WHEN** the plan is read
- **THEN** it has accounts

### Requirement: `platform/FR-241` - the generated pages test expects a members' page at sign-in

The generated pages test SHALL expect a signed-out visitor at each
members' page to land on `/sign-in`, and at every other page to land on
its own address.

#### Scenario: a members' home page {#platform/FR-241/S1}
- **GIVEN** the plan of `platform/FR-240/S1`
- **WHEN** the rendered pages test's `@paths` are followed through the rendered router as a signed-out visitor
- **THEN** it expects `/about` at `/about` and `/` at `/sign-in`, and each path lands where it expects
