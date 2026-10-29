defmodule Lagrange.Tenancy.Workers.ExportTenant do
  @moduledoc """
  Runs one `Lagrange.Tenancy.ExportRun` (`tenancy/FR-031`). A retry resumes
  at the next unwritten part; the last attempt's failure is recorded and
  alerted, so the purge waiting on it proceeds (`tenancy/FR-032`).
  """
  @moduledoc tier: :internal
  use Oban.Worker,
    queue: :tenant_purge,
    max_attempts: 5,
    unique: [keys: [:export_id], period: :infinity, states: :incomplete]

  alias Lagrange.Tenancy.Export
  alias Lagrange.Tenancy.ExportRun

  @spec job(Ecto.UUID.t()) :: Oban.Job.changeset()
  def job(export_id), do: new(%{"export_id" => export_id})

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"export_id" => export_id}} = job) do
    case attempt(export_id) do
      :ok ->
        :ok

      {:error, reason} ->
        if job.attempt >= job.max_attempts, do: give_up(export_id, reason)
        {:error, reason}
    end
  end

  defp attempt(export_id) do
    Export.run(export_id)
  rescue
    exception -> {:error, Exception.message(exception)}
  end

  defp give_up(export_id, reason) do
    case Ash.get(ExportRun, export_id, authorize?: false) do
      {:ok, run} -> Export.fail(run, reason)
      {:error, _} -> :ok
    end
  end
end
