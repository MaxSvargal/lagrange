defmodule Axonn.Tenancy.Workers.TenantWorker do
  @moduledoc """
  Base for every worker that touches tenant-scoped data.

  Tenant context does not survive a hop to another process, so the callback a
  worker implements receives a scope and cannot run without one.

    * Scope is built from `args` on every attempt, so a retry never inherits
      the failed attempt's context.
    * A job whose args name no tenant, or an unresolvable one, fails without
      executing and without falling back to any default.
    * Tenant state is re-read before doing work, so a job enqueued while a
      tenant was `active` does not proceed after suspension.

  ## Usage

      defmodule MyWorker do
        use Axonn.Tenancy.Workers.TenantWorker, queue: :tenant_work

        @impl true
        def perform_scoped(%Oban.Job{args: args}, scope) do
          MyDomain.do_thing(args["thing_id"], scope: scope)
        end
      end

  Enqueue with a tenant reference — it is mandatory:

      MyWorker.new(%{tenant_id: tenant.id, thing_id: id}) |> Oban.insert()
  """

  @doc """
  Runs the job with an established tenant scope.

  Called only when `args` resolved to an `active` tenant. Every tenant-scoped
  call inside must pass `scope:`.
  """
  @callback perform_scoped(Oban.Job.t(), Axonn.Scope.t()) ::
              :ok | {:ok, term()} | {:error, term()} | {:cancel, term()}

  defmacro __using__(opts) do
    quote do
      use Oban.Worker, unquote(opts)

      @behaviour Axonn.Tenancy.Workers.TenantWorker

      @impl Oban.Worker
      def perform(%Oban.Job{} = job) do
        Axonn.Tenancy.Workers.TenantWorker.run(__MODULE__, job)
      end

      defoverridable perform: 1
    end
  end

  @doc false
  def run(module, %Oban.Job{args: args} = job) do
    # Built fresh here, on every attempt, from args alone.
    case Axonn.Scope.from_job_args(args) do
      {:ok, scope} ->
        emit(:executed, %{worker: module, tenant_id: Axonn.Scope.tenant_id(scope)})
        module.perform_scoped(job, scope)

      {:error, reason} ->
        emit(:refused, %{worker: module, reason: reason, tenant_id: args["tenant_id"]})

        # `:cancel` rather than `:error`: retrying will not make a gone or
        # suspended tenant runnable.
        {:cancel, reason}
    end
  end

  # Every job's tenant attribution is observable, as is the reason a job was
  # refused before executing.
  defp emit(event, metadata) do
    :telemetry.execute([:axonn, :tenancy, :worker, event], %{count: 1}, metadata)
  end
end
