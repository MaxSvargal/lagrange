defmodule Axonn.Tenancy.Workers.ResumeSuspendedJobs do
  @moduledoc """
  Runs again the jobs a tenant's suspension cancelled, once `:resume` has
  returned it to service (`tenancy/FR-019`).

  It retries the tenant's jobs cancelled with `{:cancel, :tenant_suspended}`
  since the suspension began, of workers that take `resume: true`. A job
  whose worker and args are already waiting, or cancelled again later, is
  retried once. An offboarding or missing tenant's job is cancelled, so
  nothing of it is retried.
  """
  use Axonn.Tenancy.Workers.TenantWorker,
    queue: :tenancy_reconcile,
    mode: :system,
    max_attempts: 5,
    unique: [keys: [:tenant_id, :since], period: :infinity, states: :incomplete]

  import Ecto.Query

  require Logger

  alias Axonn.Tenancy.Workers.TenantWorker

  @suspended "%failed with {:cancel, :tenant_suspended}%"
  @waiting ~w(available scheduled retryable executing)

  @doc "The job for `tenant_id`, suspended at `since` (`nil` when unknown)."
  @spec job(Ecto.UUID.t(), DateTime.t() | nil) :: Oban.Job.changeset()
  def job(tenant_id, since),
    do: new(%{"tenant_id" => tenant_id, "since" => since && DateTime.to_iso8601(since)})

  @impl TenantWorker
  def perform_scoped(%Oban.Job{args: %{"tenant_id" => tenant_id} = args}, _opts) do
    oban = Axonn.Platform.Config.oban()
    ids = tenant_id |> cancelled(since(args)) |> once(tenant_id)
    {:ok, count} = Oban.retry_all_jobs(oban, where(Oban.Job, [j], j.id in ^ids))
    Logger.info("suspended jobs resumed", tenant_id: tenant_id, jobs: count)
    :ok
  end

  defp since(%{"since" => since}) when is_binary(since) do
    {:ok, at, _offset} = DateTime.from_iso8601(since)
    at
  end

  defp since(_args), do: nil

  defp cancelled(tenant_id, since) do
    Oban.Job
    |> where([j], j.state == "cancelled")
    |> where([j], fragment("?->>'tenant_id' = ?", j.args, ^tenant_id))
    |> where(
      [j],
      fragment("?[array_length(?, 1)]->>'error' LIKE ?", j.errors, j.errors, ^@suspended)
    )
    |> after_suspension(since)
    |> order_by([j], desc: j.id)
    |> select([j], %{id: j.id, worker: j.worker, args: j.args})
    |> all()
    |> Enum.filter(&resumes?(&1.worker))
  end

  defp after_suspension(query, nil), do: query
  defp after_suspension(query, since), do: where(query, [j], j.cancelled_at >= ^since)

  defp once(jobs, tenant_id) do
    waiting =
      Oban.Job
      |> where([j], j.state in @waiting)
      |> where([j], fragment("?->>'tenant_id' = ?", j.args, ^tenant_id))
      |> where([j], j.worker in ^Enum.map(jobs, & &1.worker))
      |> select([j], {j.worker, j.args})
      |> all()
      |> MapSet.new()

    jobs
    |> Enum.uniq_by(&{&1.worker, &1.args})
    |> Enum.reject(&MapSet.member?(waiting, {&1.worker, &1.args}))
    |> Enum.map(& &1.id)
  end

  defp resumes?(worker) do
    case Oban.Worker.from_string(worker) do
      {:ok, module} -> TenantWorker.resumes?(module)
      {:error, _reason} -> false
    end
  end

  defp all(query), do: Oban.Repo.all(Oban.config(Axonn.Platform.Config.oban()), query)
end
