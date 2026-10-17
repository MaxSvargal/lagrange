defmodule Axonn.Tenancy.Workers.AllTenantsWorker do
  @moduledoc """
  Fans scheduled work out across every active tenant.

  One job per tenant, never a loop inside one job: a loop would put two
  tenants' contexts in one unit of work, let one tenant's failure stop the
  rest, and re-run succeeded tenants on retry. Each enqueued job carries its
  own tenant reference and retries independently.
  """
  use Oban.Worker, queue: :tenant_work, max_attempts: 3

  alias Axonn.Tenancy

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"worker" => worker} = args}) do
    module = String.to_existing_atom(worker)
    extra = Map.get(args, "args", %{})

    {:ok, tenants} = Tenancy.list_active_tenants(authorize?: false)

    jobs =
      Enum.map(tenants, fn tenant ->
        extra
        |> Map.put("tenant_id", tenant.id)
        |> module.new()
      end)

    inserted = Oban.insert_all(jobs)

    :telemetry.execute(
      [:axonn, :tenancy, :worker, :fanned_out],
      %{count: length(inserted)},
      %{worker: module}
    )

    :ok
  end

  @doc """
  Enqueues `worker` once for every active tenant.

  `worker` must be a module using `Axonn.Tenancy.Workers.TenantWorker`.
  """
  @spec fan_out(module(), map()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def fan_out(worker, args \\ %{}) do
    %{"worker" => to_string(worker), "args" => args}
    |> new()
    |> Oban.insert()
  end
end
