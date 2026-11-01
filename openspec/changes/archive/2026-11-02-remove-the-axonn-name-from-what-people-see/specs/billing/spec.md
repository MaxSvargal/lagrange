## ADDED Requirements

### Requirement: `billing/FR-034` — a product declares its price list

`Lagrange.Billing.seed_plans/0` SHALL seed the file `config :lagrange_billing,
:plans_path` names, as a path or `{app, relative_path}`. No price list SHALL be a
default: `priv/billing/plans.sample.yaml` is a starting point a product copies.
With the key unset it SHALL return an error naming the key and write nothing.

#### Scenario: the declared file is seeded {#billing/FR-034/S1}
- **WHEN** `plans_path` names a product's file
- **THEN** `seed_plans/0` writes that file's plans

#### Scenario: an unset key fails naming it {#billing/FR-034/S2}
- **WHEN** `plans_path` is unset
- **THEN** `seed_plans/0` answers an error naming `plans_path` and no plan is written
