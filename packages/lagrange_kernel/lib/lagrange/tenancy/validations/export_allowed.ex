defmodule Lagrange.Tenancy.Validations.ExportAllowed do
  @moduledoc """
  Refuses an owner's export request while an export runs, or within 24 hours
  of the last request (`tenancy/FR-031`), naming the export or the next
  allowed time.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Tenancy.ExportRun

  @window_seconds 24 * 60 * 60

  @impl true
  def validate(changeset, _opts, _context) do
    tenant_id = Ash.Changeset.get_attribute(changeset, :tenant_id)

    with :ok <- not_in_flight(tenant_id), do: not_rate_limited(tenant_id)
  end

  defp not_in_flight(tenant_id) do
    in_flight =
      ExportRun
      |> Ash.Query.for_read(:in_flight, %{tenant_id: tenant_id})
      |> Ash.read!(authorize?: false)

    case in_flight do
      [] ->
        :ok

      [run | _] ->
        {:error,
         field: :tenant_id,
         message: "export #{run.id} is still running",
         vars: [export_id: run.id, reason: :export_in_flight]}
    end
  end

  defp not_rate_limited(tenant_id) do
    latest =
      ExportRun
      |> Ash.Query.for_read(:latest, %{tenant_id: tenant_id, trigger: :requested})
      |> Ash.read!(authorize?: false)

    with [run] <- latest,
         next = DateTime.add(run.inserted_at, @window_seconds, :second),
         :gt <- DateTime.compare(next, DateTime.utc_now()) do
      {:error,
       field: :tenant_id,
       message:
         "one export per 24 hours; the next may be requested at #{DateTime.to_iso8601(next)}",
       vars: [next_allowed_at: next, reason: :rate_limited]}
    else
      _allowed -> :ok
    end
  end
end
