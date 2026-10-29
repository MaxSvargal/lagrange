defmodule Lagrange.Billing.Extension do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Billing and payments as a product registers them (`platform/FR-077`): the
  `billing_events` queue, the renewal schedule and the rates check. A product
  without an `extensions` section runs it by default.
  """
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
  def boot_checks do
    [
      rates: fn ->
        if Lagrange.Billing.Rates.both_keys_set?(),
          do:
            {:warn,
             "`config :lagrange_platform, Lagrange.Billing.Rates, rates:` is ignored: " <>
               "`Lagrange.Billing, rates:` is set. Remove the old key."},
          else: :ok
      end
    ]
  end
end
