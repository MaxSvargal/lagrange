defmodule Lagrange.Billing.DerivedExamplesTest do
  @moduledoc """
  `verification/FR-1233/S2`: billing's domain under the derived examples, with
  billing's product and its seed for `CreditGrant`; the lock holds every key
  it derives (`verification/FR-1236`), so a key that stops being derived
  fails the run.
  """
  # guards: verification/FR-9112
  use Lagrange.Examples.Domain,
    domain: Lagrange.Billing,
    product: Lagrange.Billing.DerivedExamplesTest.Product,
    lock: "test/lagrange/billing/derived_examples.lock",
    skip: [
      {{Lagrange.Billing.Subscription, :start},
       "it settles the start charge its payment_ref names, which a generated input never names; " <>
         "billing's hand tests start a subscription from a paid checkout"}
    ]
end
