defmodule Lagrange.Billing.Extension do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Billing and payments as a product registers them (`platform/FR-077`): the
  `billing_events` queue, the renewal schedule, the provider's notification
  route, the billing domain and its migrations, the rates check and a warning
  per config key still under `:lagrange_platform`. A product without an
  `extensions` section runs it by default.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def queues, do: [billing_events: 2]

  @impl Lagrange.Extension
  def crontab, do: Lagrange.Billing.crontab()

  @impl Lagrange.Extension
  def provides, do: [:billing]

  @impl Lagrange.Extension
  def requires, do: [:metering]

  @impl Lagrange.Extension
  def routes do
    quote do
      scope "/billing/webhooks", LagrangeWeb do
        post("/credit-packs", BillingNotificationController, :receive)
        post("/:source", BillingNotificationController, :receive)
      end
    end
  end

  @impl Lagrange.Extension
  def setup_steps do
    [
      {"seed_billing_plans", fn -> seeded(&Lagrange.Billing.seed_plans/0) end},
      {"seed_credit_packs", fn -> seeded(&Lagrange.Billing.seed_credit_packs/0) end}
    ]
  end

  defp seeded(seed) do
    with {:ok, keys} <- Lagrange.Platform.Release.with_repo([:ash, :ecto_sql], seed),
         do: {:ok, "seeded: #{Lagrange.Platform.Release.fmt(keys)}"}
  end

  @impl Lagrange.Extension
  def ash_domains, do: [Lagrange.Billing]

  @impl Lagrange.Extension
  def migrations_path, do: Application.app_dir(:lagrange_billing, "priv/repo/migrations")

  @impl Lagrange.Extension
  def config_keys do
    [
      {:lagrange_billing, Lagrange.Billing,
       [
         rates: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_BILLING_RATES",
           former: ["<APP>_BILLING_RATES"]
         ]
       ]},
      {:payment_providers, :ameriabank,
       [
         mode: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_AMERIABANK_MODE",
           former: ["AMERIABANK_MODE"],
           not_in: [:test]
         ],
         bindings: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_AMERIABANK_BINDINGS",
           former: ["AMERIABANK_BINDINGS"],
           not_in: [:test]
         ],
         language: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_AMERIABANK_LANGUAGE",
           former: ["AMERIABANK_LANGUAGE"],
           not_in: [:test]
         ],
         currencies: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_AMERIABANK_CURRENCIES",
           former: ["AMERIABANK_CURRENCIES"],
           not_in: [:test]
         ]
       ]},
      {:payment_providers, :tochka,
       [
         merchant_id: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_TOCHKA_MERCHANT_ID",
           former: ["TOCHKA_MERCHANT_ID"],
           not_in: [:test]
         ],
         vat_type: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_TOCHKA_VAT_TYPE",
           former: ["TOCHKA_VAT_TYPE"],
           not_in: [:test]
         ]
       ]}
    ]
  end

  @impl Lagrange.Extension
  def boot_checks do
    Lagrange.Config.moved_key_checks(:lagrange_billing,
      moved_billing: Lagrange.Billing,
      moved_rates: Lagrange.Billing.Rates,
      moved_payments: Lagrange.Billing.Payments,
      moved_sales_contact_url: :sales_contact_url
    ) ++
      [
        rates: fn ->
          if Lagrange.Billing.Rates.both_keys_set?(),
            do:
              {:warn,
               "`config :lagrange_billing, Lagrange.Billing.Rates, rates:` is ignored: " <>
                 "`Lagrange.Billing, rates:` is set. Remove the old key."},
            else: :ok
        end,
        paid_plans_without_a_row: fn -> Lagrange.Billing.unlisted_paid_plans_check() end
      ]
  end
end
