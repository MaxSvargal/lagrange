defmodule Lagrange.Tenancy.Workers.StrandedTenantDiscard do
  @moduledoc """
  Destroys one row `Lagrange.Tenancy.Workers.TenancyReconciler` reported as
  wreckage.

  Detection and destruction are separate passes, and this job's `oban_jobs`
  row (tenant id, conditions, time) is the durable record that outlives the
  tenant. Queued without delay, to keep the promise that a stranded name frees
  itself within `Lagrange.Tenancy.stranded_sweep_minutes/0`.

  The row may have changed since detection, so it re-asks
  `Lagrange.Tenancy.Stranded.stranded?/1` (never `abandoned_provision?/1`) and
  logs and leaves alone a row that is not wreckage.
  """
  @moduledoc tier: :internal
  # One pending discard per tenant, so a failing row does not gather a job per
  # sweep. `:incomplete` lets a later sweep queue again once a job finishes.
  use Oban.Worker,
    queue: :tenancy_reconcile,
    max_attempts: 3,
    unique: [keys: [:tenant_id], period: :infinity, states: :incomplete]

  require Ash.Query
  require Logger

  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Stranded
  alias Lagrange.Tenancy.Tenant

  @doc """
  The job that discards `tenant`, carrying what it was detected for.

  The args are the surviving record of the detection.
  """
  @spec job(Tenant.t() | map(), [atom()]) :: Oban.Job.changeset()
  def job(tenant, conditions) do
    new(%{
      "tenant_id" => tenant.id,
      "conditions" => Enum.map(conditions, &to_string/1),
      "detected_at" => DateTime.to_iso8601(DateTime.utc_now())
    })
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"tenant_id" => tenant_id} = args}) do
    case stored(tenant_id) do
      nil ->
        # Already gone (reclaim, earlier attempt, operator): nothing to do.
        :ok

      tenant ->
        discard(tenant, args)
    end
  end

  defp discard(tenant, args) do
    if Stranded.stranded?(tenant) do
      destroy(tenant, args)
    else
      Logger.info(fn ->
        "tenancy discard: #{tenant.id} is no longer stranded " <>
          "(detected #{inspect(args["conditions"])} at #{args["detected_at"]}), leaving it alone"
      end)

      :ok
    end
  end

  defp destroy(tenant, args) do
    case Tenancy.discard_stranded_tenant(tenant, actor: sweep_actor(), authorize?: false) do
      :ok ->
        :ok

      {:error, error} ->
        # Returned, not swallowed: a refusal means the row changed or guard and
        # predicate disagree. Oban keeps the exhausted job as the record.
        {:error,
         "could not discard stranded tenant #{tenant.id} " <>
           "(detected #{inspect(args["conditions"])} at #{args["detected_at"]}): #{inspect(error)}"}
    end
  end

  defp stored(tenant_id) do
    Tenant
    |> Ash.Query.filter(id == ^tenant_id)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, tenant} -> tenant
      {:error, _error} -> nil
    end
  end

  # `IsStranded` refuses a discard with no actor. The sweep names itself so the
  # lifecycle event tells it apart from a person.
  defp sweep_actor, do: %{id: :tenancy_reconciler, platform_admin?: true}
end
