defmodule Axonn.Billing.Workers.ReportUsage do
  @moduledoc """
  The hourly overage report. A no-op while billing is off.
  Unique over the hour, so a slow run is never overlapped by the next.
  """
  use Oban.Worker, queue: :billing_events, unique: [period: 3_600]

  @impl Oban.Worker
  def perform(_job), do: Axonn.Billing.report_usage()
end
