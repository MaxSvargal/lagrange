defmodule Lagrange.Tenancy.Workers.TenantWorker do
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
        use Lagrange.Tenancy.Workers.TenantWorker, queue: :tenant_work

        @impl true
        def perform_scoped(%Oban.Job{args: args}, scope) do
          MyDomain.do_thing(args["thing_id"], scope: scope)
        end
      end

  Enqueue with a tenant reference — it is mandatory:

      MyWorker.new(%{tenant_id: tenant.id, thing_id: id}) |> Oban.insert()

  ## `mode: :system`

  A job that keeps work a person already has, or tells them about it, must
  still run for a suspended tenant. `use ..., mode: :system` runs it for an
  `active` or `suspended` tenant, passing `Lagrange.Scope.system_opts/1` in
  place of a scope, since a scope always names an active tenant. A missing,
  provisioning or offboarding tenant is still cancelled.

  ## `resume:`

  A job cancelled because its tenant was suspended, `{:cancel,
  :tenant_suspended}`, runs again when the tenant is resumed
  (`Lagrange.Tenancy.Workers.ResumeSuspendedJobs`, `tenancy/FR-019`). It
  defaults to `true` in the default mode and `false` under `mode: :system`,
  which suspension does not cancel. A periodic sweep whose next pass covers
  the missed one takes `resume: false`.
  """
  @moduledoc tier: :extension

  @doc """
  Runs the job with an established tenant scope.

  Called only when `args` resolved to an `active` tenant, or a `suspended` one
  under `mode: :system`. Every tenant-scoped call inside must pass `scope:`,
  or the system options it was handed.
  """
  @callback perform_scoped(Oban.Job.t(), Lagrange.Scope.t() | keyword()) ::
              :ok | {:ok, term()} | {:error, term()} | {:cancel, term()}

  defmacro __using__(opts) do
    {mode, opts} = Keyword.pop(opts, :mode, :active)
    {resume?, opts} = Keyword.pop(opts, :resume, mode == :active)

    quote do
      use Oban.Worker, unquote(opts)

      @behaviour Lagrange.Tenancy.Workers.TenantWorker

      @impl Oban.Worker
      def perform(%Oban.Job{} = job) do
        Lagrange.Tenancy.Workers.TenantWorker.run(__MODULE__, job, unquote(mode))
      end

      @doc false
      def __resume_after_suspension__, do: unquote(resume?)

      defoverridable perform: 1
    end
  end

  @doc "Whether `module` is a `TenantWorker` whose suspended jobs run again on resume."
  @spec resumes?(module()) :: boolean()
  def resumes?(module),
    do:
      function_exported?(module, :__resume_after_suspension__, 0) and
        module.__resume_after_suspension__()

  @doc false
  def run(module, %Oban.Job{args: args} = job, mode \\ :active) do
    # Built fresh here, on every attempt, from args alone.
    case resolve(args, mode) do
      {:ok, scope} ->
        emit(:executed, %{worker: module, tenant_id: tenant_id(scope)})
        module.perform_scoped(job, scope)

      {:error, reason} ->
        emit(:refused, %{worker: module, reason: reason, tenant_id: args["tenant_id"]})

        # `:cancel` rather than `:error`: retrying will not make a gone or
        # suspended tenant runnable.
        {:cancel, reason}
    end
  end

  defp resolve(args, :active), do: Lagrange.Scope.from_job_args(args)

  defp resolve(args, :system) do
    source = Lagrange.Config.fetch_env!(:lagrange_resource, :tenant_source)

    with id when is_binary(id) <- args["tenant_id"] || args[:tenant_id],
         {:ok, tenant} <- source.fetch(id) do
      case source.state(tenant) do
        state when state in [:active, :suspended] -> {:ok, Lagrange.Scope.system_opts(tenant.id)}
        :provisioning -> {:error, :tenant_provisioning}
        :offboarding -> {:error, :tenant_offboarding}
      end
    else
      :error -> {:error, :tenant_not_found}
      _no_tenant -> {:error, :tenant_not_determinable}
    end
  end

  defp tenant_id(%Lagrange.Scope{} = scope), do: Lagrange.Scope.tenant_id(scope)
  defp tenant_id(opts), do: Keyword.fetch!(opts, :tenant)

  # Every job's tenant attribution is observable, as is the reason a job was
  # refused before executing.
  defp emit(event, metadata) do
    :telemetry.execute([:lagrange, :tenancy, :worker, event], %{count: 1}, metadata)
  end
end
