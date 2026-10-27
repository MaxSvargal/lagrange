defmodule Lagrange.Billing.Workers.RenewalSweep do
  @moduledoc """
  The hourly renewal sweep (`billing/FR-004`): renews every subscription
  past due and records consumption that arrived after its period was
  charged. Unique over the hour, so a slow run is never overlapped.
  """
  use Oban.Worker, queue: :billing_events, unique: [period: 3_600]

  @impl Oban.Worker
  def perform(_job), do: Lagrange.Billing.Subscriptions.sweep()
end
