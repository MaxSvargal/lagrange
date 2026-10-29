defmodule Lagrange.Tenancy.Workers.PurgeTenant do
  @moduledoc """
  Purges a finalized organization: the lifecycle's `purge` step (Storage
  removes its stored objects and workspace), then its content rows
  (`tenancy/FR-015`).

  Pass 1 first waits for the organization's export (`tenancy/FR-032`),
  snoozing while it runs, and queues pass 2 an hour later, for work that
  wrote after it. A tenant id that still has a `tenants` row is cancelled,
  never purged.
  """
  use Oban.Worker,
    queue: :tenant_purge,
    max_attempts: 20,
    unique: [keys: [:tenant_id, :pass], period: :infinity, states: :incomplete]

  require Logger

  alias Lagrange.Tenancy.Export
  alias Lagrange.Tenancy.Lifecycle
  alias Lagrange.Tenancy.Purge
  alias Lagrange.Tenancy.Tenant

  @second_pass_after 3600

  @spec job(Ecto.UUID.t(), pos_integer(), keyword()) :: Oban.Job.changeset()
  def job(tenant_id, pass \\ 1, opts \\ []),
    do: new(%{"tenant_id" => tenant_id, "pass" => pass}, opts)

  @doc """
  Queues pass 1 for a tenant whose row is already gone, such as one finalized
  before the purge existed. Refuses a live tenant.
  """
  @spec enqueue(String.t()) ::
          {:ok, Oban.Job.t()} | {:error, :tenant_still_exists | :not_a_tenant_id | term()}
  def enqueue(tenant_id) do
    with {:ok, tenant_id} <- Ecto.UUID.cast(tenant_id) |> or_not_an_id(),
         :absent <- tenant_row(tenant_id) do
      Oban.insert(job(tenant_id))
    else
      :present -> {:error, :tenant_still_exists}
      {:error, reason} -> {:error, reason}
    end
  end

  defp or_not_an_id(:error), do: {:error, :not_a_tenant_id}
  defp or_not_an_id(ok), do: ok

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"tenant_id" => tenant_id} = args}) do
    pass = Map.get(args, "pass", 1)

    with :absent <- tenant_row(tenant_id),
         :ok <- await_export(tenant_id, pass),
         :ok <- Lifecycle.run(:purge, [tenant_id]),
         {:ok, removed} <- Purge.run(tenant_id),
         :ok <- next_pass(tenant_id, pass) do
      Logger.info("tenant purge pass done",
        tenant_id: tenant_id,
        pass: pass,
        rows: removed |> Map.values() |> Enum.sum()
      )

      :ok
    else
      :present -> {:cancel, :tenant_still_exists}
      {:snooze, seconds} -> {:snooze, seconds}
      {:error, reason} -> {:error, reason}
    end
  end

  defp await_export(tenant_id, 1), do: Export.await(tenant_id)
  defp await_export(_tenant_id, _pass), do: :ok

  defp tenant_row(tenant_id) do
    case Ash.get(Tenant, tenant_id, authorize?: false, not_found_error?: false) do
      {:ok, nil} -> :absent
      {:ok, _tenant} -> :present
      {:error, reason} -> {:error, reason}
    end
  end

  defp next_pass(tenant_id, 1) do
    case Oban.insert(job(tenant_id, 2, schedule_in: @second_pass_after)) do
      {:ok, _job} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp next_pass(_tenant_id, _pass), do: :ok
end
