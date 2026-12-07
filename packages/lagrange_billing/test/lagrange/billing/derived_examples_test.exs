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
    derive: [:constraints, :identities, :read_back, :references, :without_argument],
    lock: "test/lagrange/billing/derived_examples.lock",
    skip: [
      {{Lagrange.Billing.Subscription, :start},
       "it settles the start charge its payment_ref names, which a generated input never names; " <>
         "billing's hand tests start a subscription from a paid checkout"},
      {{Lagrange.Billing.SubscriptionCharge, :by_payment, :another_tenant},
       "it selects by a provider and ref argument no generated input matches to the seeded row, " <>
         "so even the row's own member reads nothing and the other tenant's empty read proves nothing"},
      {{Lagrange.Billing.CreditPurchase, :by_payment, :another_tenant},
       "it selects by a provider and provider_ref argument no generated input matches to the seeded row, " <>
         "so even the row's own member reads nothing and the other tenant's empty read proves nothing"},
      # The actions the kit cannot build fail the run unless named here (kit-verify-1201 F7); no
      # test of the package runs them yet, so each reason says so.
      {{Lagrange.Billing.Subscription, :request_plan_change},
       "a generic action that asks the provider through RequestAtProvider; no derivation and no " <>
         "hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Billing.Subscription, :request_cancel},
       "a generic action that asks the provider through RequestAtProvider; no derivation and no " <>
         "hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Billing.Subscription, :request_credit},
       "a generic action that asks the provider through RequestAtProvider; no derivation and no " <>
         "hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Billing.CreditReservation, :read},
       "its settled_within_credits check has no builder; contract/credit_reservation_test.exs runs the reservation"},
      {{Lagrange.Billing.CreditReservation, :by_key},
       "its settled_within_credits check has no builder; contract/credit_reservation_test.exs runs the reservation"},
      {{Lagrange.Billing.CreditReservation, :open_until},
       "its settled_within_credits check has no builder; contract/credit_settlement_test.exs runs the sweep"},
      {{Lagrange.Billing.CreditReservation, :relevant},
       "its settled_within_credits check has no builder; contract/covered_consumption_test.exs reads it"},
      {{Lagrange.Billing.CreditReservation, :settle},
       "its settled_within_credits check has no builder; contract/credit_settlement_test.exs runs it"},
      {{Lagrange.Billing.CreditReservation, :close},
       "its settled_within_credits check has no builder; contract/credit_settlement_test.exs runs it"},
      {{Lagrange.Billing.CreditPack, :seed},
       "its :key must match ~r/\\A[a-z0-9_-]+\\z/ and the kit's generator ignores `match:`; no hand " <>
         "test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Billing.CreditPack, :read},
       "seeding a pack draws a :key its `match:` refuses (the kit's generator ignores `match:`); no " <>
         "hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Billing.CreditPack, :update},
       "seeding a pack draws a :key its `match:` refuses (the kit's generator ignores `match:`); no " <>
         "hand test yet (report-what-the-kit-could-not-check)"}
    ]
end
