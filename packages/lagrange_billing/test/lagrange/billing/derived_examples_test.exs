defmodule Lagrange.Billing.DerivedExamplesTest do
  @moduledoc """
  `verification/FR-1233/S2`: billing's domain under the derived examples, with
  the platform's default product and no product file of the package's own.
  """
  @seeded_grant "a seeded grant draws credits_left apart from credits, which the " <>
                  "check credits_left_within_credits refuses"

  use Lagrange.Examples.Domain,
    domain: Lagrange.Billing,
    skip: [
      {{Lagrange.Billing.CreditGrant, :read}, @seeded_grant},
      {{Lagrange.Billing.CreditGrant, :spendable}, @seeded_grant}
    ]
end
