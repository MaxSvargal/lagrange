defmodule Lagrange.Tenancy.Workers.ResumeSuspendedJobs do
  @moduledoc """
  Runs again the jobs a tenant's suspension cancelled, once `:resume` has
  returned it to service (`tenancy/FR-019`).

  It retries the tenant's jobs cancelled with `{:cancel, :tenant_suspended}`
  since the suspension began, of workers that take `resume: true`. Jobs
  are told apart as their worker's `unique: [keys: ...]` tells them apart,
  or by all their args: one already waiting, or cancelled again later, is
  retried once. It runs a few seconds after the resume, so a job that
  cancelled itself as the resume committed is caught. An offboarding or
  missing tenant's job is cancelled, so nothing of it is retried.
  """
  @moduledoc tier: :internal
  use Lagrange.Tenancy.Workers.TenantWorker,
    queue: :tenancy_reconcile,
    mode: :system,
    max_attempts: 5,
    unique: [keys: [:tenant_id, :since], period: :infinity, states: :incomplete]

  import Ecto.Query

  require Logger

  alias Lagrange.Tenancy.Workers.TenantWorker

  @suspended "%failed with {:cancel, :tenant_suspended}%"
  @waiting ~w(available scheduled retryable executing)
  @settle_seconds 5

  @doc "The job for `tenant_id`, suspended at `since` (`nil` when unknown)."
  @spec job(Ecto.UUID.t(), DateTime.t() | nil) :: Oban.Job.changeset()
  def job(tenant_id, since),
    do:
      new(%{"tenant_id" => tenant_id, "since" => since && DateTime.to_iso8601(since)},
        schedule_in: @settle_seconds
      )

  @impl TenantWorker
  def perform_scoped(%Oban.Job{args: %{"tenant_id" => tenant_id} = args}, _opts) do
    oban = Lagrange.Platform.Config.oban()
    since = since(args)
    warn_if_pruned(oban, tenant_id, since)
    ids = tenant_id |> cancelled(since) |> once(tenant_id)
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
      |> select([j], %{worker: j.worker, args: j.args})
      |> all()
      |> MapSet.new(&identity/1)

    jobs
    |> Enum.uniq_by(&identity/1)
    |> Enum.reject(&MapSet.member?(waiting, identity(&1)))
    |> Enum.map(& &1.id)
  end

  defp identity(%{worker: worker, args: args}) do
    with {:ok, module} <- Oban.Worker.from_string(worker),
         keys when is_list(keys) <- module.__opts__()[:unique][:keys] do
      {worker, Map.take(args, Enum.map(keys, &to_string/1))}
    else
      _no_keys -> {worker, args}
    end
  end

  defp warn_if_pruned(_oban, _tenant_id, nil), do: :ok

  defp warn_if_pruned(oban, tenant_id, since) do
    with {Oban.Plugins.Pruner, opts} <-
           List.keyfind(Oban.config(oban).plugins, Oban.Plugins.Pruner, 0),
         max_age = Keyword.get(opts, :max_age, 60),
         true <- DateTime.diff(DateTime.utc_now(), since) > max_age do
      Logger.warning("suspended longer than cancelled jobs are kept; some may be gone",
        tenant_id: tenant_id,
        since: since,
        max_age: max_age
      )
    end

    :ok
  end

  defp resumes?(worker) do
    case Oban.Worker.from_string(worker) do
      {:ok, module} -> TenantWorker.resumes?(module)
      {:error, _reason} -> false
    end
  end

  defp all(query), do: Oban.Repo.all(Oban.config(Lagrange.Platform.Config.oban()), query)
end
