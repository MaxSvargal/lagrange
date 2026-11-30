defmodule Lagrange.Billing.DerivedExamplesTest do
  @moduledoc """
  `verification/FR-1233/S2`: billing's domain under the derived examples, with
  the platform's default product and no product file of the package's own.
  """
  use Lagrange.Examples.Domain,
    domain: Lagrange.Billing,
    skip: [
      {{Lagrange.Billing.CreditGrant, :read},
       "a seeded grant draws credits_left apart from credits, which the check credits_left_within_credits refuses"},
      {{Lagrange.Billing.CreditGrant, :spendable},
       "a seeded grant draws credits_left apart from credits, which the check credits_left_within_credits refuses"}
    ]
end
