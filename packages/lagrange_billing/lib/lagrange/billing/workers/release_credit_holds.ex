defmodule Lagrange.Billing.Workers.ReleaseCreditHolds do
  @moduledoc """
  The sweep that releases credit reservations left open past their hold time
  (`billing/FR-033`), every ten minutes. Unique over the run, so a slow one is
  never overlapped.
  """
  use Oban.Worker, queue: :billing_events, unique: [period: 540]

  @impl Oban.Worker
  def perform(_job) do
    _released = Lagrange.Billing.CreditReservations.release_abandoned()
    :ok
  end
end
