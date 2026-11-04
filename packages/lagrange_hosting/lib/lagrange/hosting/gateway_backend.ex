defmodule Lagrange.Hosting.GatewayBackend do
  @moduledoc """
  The state table for one environment: what its sandbox is doing, on
  what availability terms, and at what address.

  the product's cold-start plug reads `sandbox_report/1` for a request that
  arrives at an environment whose sandbox is not serving, and
  `Lagrange.Hosting.Workers.ColdStartWorker` calls `start_sandbox/1` to start it
  on demand.

  `sandbox_report/1` resolves through
  `Lagrange.Hosting.environment_sandbox_drift/1`, the same read used under
  `environment_sandbox_state/1` and the product port's `preview/2`, so a surface
  and the gateway cannot disagree about what a sandbox is doing. Reading a
  state never provisions one: an environment that has never had a sandbox
  stays `:absent` here as it does there.

  Un-scoped, same as `Lagrange.Hosting.Routing.HostResolution`: a request arriving at
  the gateway carries a hostname, and the hostname is what determines the
  tenant, so the read precedes any scope. What is reachable through here is
  an environment's lifecycle state and the address of its sandbox, nothing
  of the tenant's own data, and nothing a caller supplies is echoed back.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Workers.ColdStartWorker

  @typedoc """
  What the gateway consumes: the sandbox's state, the environment's
  availability mode, and its address when there is one.
  """
  @type sandbox_state :: %{
          required(:state) => :running | :stopped | :starting | :provisioning | :failed,
          required(:availability_mode) => :on_demand | :always_running,
          optional(:address) => String.t()
        }

  @typedoc """
  The state table, plus the two answers `gateway_state/1` collapses into it:
  what the mechanism reported and what the registry row believes.

  Kept out of `t:sandbox_state/0`: that type declares what a consumer of the
  table may depend on, and a caller that only routes traffic does not need
  to know that a `:failed` report is sometimes repairable.
  the product's cold-start plug, the one caller that does, asks for this instead.
  """
  @type sandbox_report :: %{
          required(:state) => :running | :stopped | :starting | :provisioning | :failed,
          required(:availability_mode) => :on_demand | :always_running,
          required(:reported) => ExSandbox.Mechanism.status() | :absent,
          required(:recorded) => atom() | nil,
          required(:failure_reason) => atom() | nil,
          optional(:address) => String.t()
        }

  @doc """
  The environment's sandbox as the gateway's state table understands it,
  carrying what the mechanism reported and what the row believes alongside
  the table. Returns `{:error, :unknown_environment}` when the environment
  does not exist.

  One read and not two: asking for the table and then asking again for the
  drift would put two mechanism `status/1` calls on a request path and let
  them disagree between the calls, which is the drift this exists to detect.
  """
  @spec sandbox_report(String.t() | nil) :: {:ok, sandbox_report()} | {:error, atom()}
  def sandbox_report(environment_id) when is_binary(environment_id) do
    case fetch_environment(environment_id) do
      {:ok, environment} -> {:ok, report(environment)}
      {:error, reason} -> {:error, reason}
    end
  end

  def sandbox_report(_other), do: {:error, :unknown_environment}

  @doc """
  Starts the environment's sandbox, because a request arrived for one that is
  stopped and started on demand.

  ⚠️ Calls `Lagrange.Hosting.repair_sandbox/2` and nothing else. A start written
  here would be a second start path over the same resources, with its own
  idea of when a sandbox is reachable, and the two would diverge in exactly
  the situation that matters: a sandbox that is slow to come up.

  The repair rather than `Lagrange.Hosting.Lifecycle.start_sandbox/2` directly,
  because the thing a request wakes may be more broken than stopped: a
  platform restart takes the compute with it, and the row still names a
  sandbox nothing has any more. The repair starts what is stopped, rebuilds
  the compute of what is gone, and refuses what it cannot read.
  """
  @spec start_sandbox(String.t() | nil, keyword()) :: {:ok, sandbox_state()} | {:error, atom()}
  def start_sandbox(environment_id, opts \\ [])

  def start_sandbox(nil, _opts), do: {:error, :unknown_environment}

  def start_sandbox(environment_id, opts) when is_binary(environment_id) do
    with {:ok, environment} <- fetch_environment(environment_id),
         {:ok, record} <- Hosting.sandbox_for_environment(environment.id) do
      case Hosting.repair_sandbox(record, opts) do
        {:ok, _repaired} ->
          {:ok, table(report(environment))}

        {:error, reason} ->
          Logger.warning(
            "gateway: starting the sandbox for #{environment.id} failed: #{inspect(reason)}"
          )

          {:error, :unavailable}
      end
    else
      # An environment with no sandbox row has nothing to start. Reported as
      # unavailable rather than provisioned on demand: provisioning is a
      # person's act on a surface built to ask for it, and a request that
      # provisioned one would put a database, a role and a credential behind an
      # anonymous HTTP request.
      {:error, :not_found} -> {:error, :unavailable}
      {:error, reason} -> {:error, reason}
    end
  end

  def start_sandbox(_other, _opts), do: {:error, :unknown_environment}

  @doc """
  For a request the edge could not deliver to a running sandbox: queues one
  check of its application (`routing/FR-058`), or answers `:nothing_built`
  for a site nobody has built yet (`sandbox/FR-286`).
  """
  @spec check_application(String.t()) :: :ok | :nothing_built | {:error, term()}
  def check_application(environment_id) do
    with {:ok, record} <- Hosting.sandbox_for_environment(environment_id, authorize?: false) do
      if Lagrange.Hosting.ApplicationLiveness.nothing_built?(record.id) do
        :nothing_built
      else
        with {:ok, _job} <- Lagrange.Hosting.Workers.CheckApplications.request(record.id), do: :ok
      end
    end
  end

  defp fetch_environment(environment_id) do
    case Ash.get(Environment, environment_id, authorize?: false) do
      {:ok, %Environment{} = environment} -> {:ok, environment}
      {:error, _reason} -> {:error, :unknown_environment}
    end
  end

  # ⚠️ `reported` (the mechanism's status) rides beside `state` because
  # `gateway_state/1` folds `:absent` (repairable) and `:unknown` (never
  # acted on) into `:failed`; `recorded` is the registry's own belief.
  #
  # The table drops both drift keys; only one caller needs them.
  defp table(report), do: Map.drop(report, [:reported, :recorded, :failure_reason])

  defp report(%Environment{} = environment) do
    %{recorded: recorded, reported: state, failure_reason: failure_reason} =
      Hosting.environment_sandbox_drift(environment.id)

    %{
      state: gateway_state(state, recorded, failure_reason),
      availability_mode: environment.availability_mode,
      reported: state,
      recorded: recorded,
      failure_reason: failure_reason
    }
    |> put_address(environment, state)
  end

  # Compute that runs an application the platform settled `failed` for the
  # tenant's reasons (`sandbox/FR-304`) is a fault, not a missing route.
  defp gateway_state(:running, :failed, cause) do
    if cause in ColdStartWorker.host_causes(), do: :running, else: :failed
  end

  defp gateway_state(state, _recorded, _cause), do: gateway_state(state)

  # ⚠️ Maps `ExSandbox.Mechanism.status/1`'s vocabulary onto the gateway's,
  # which tells a person a **wait** from a **fault**:
  #
  #   * `:provisioned` has never run, so it is `:stopped`: start on demand.
  #   * `:stopping` is a wait (`:provisioning`): a start now would race the stop.
  #   * `:absent` (nothing to route to without a person's act) and `:unknown`
  #     (the mechanism could not answer) are faults, not waits.
  defp gateway_state(:running), do: :running
  defp gateway_state(:starting), do: :starting
  defp gateway_state(:stopped), do: :stopped
  defp gateway_state(:provisioned), do: :stopped
  defp gateway_state(:stopping), do: :provisioning
  defp gateway_state(:absent), do: :failed
  defp gateway_state(:unknown), do: :failed

  # ⚠️ The key is absent rather than `nil` when there is no address: `t:report/0`
  # declares `:address` optional.
  #
  # `Lagrange.Hosting.environment_sandbox_address/2` decides which states have an
  # address at all -- shared with the product port's `preview/2` rather than restated,
  # so the gateway and the surface cannot disagree about it.
  defp put_address(report, %Environment{} = environment, state) do
    case Hosting.environment_sandbox_address(environment.id, state) do
      nil -> report
      address -> Map.put(report, :address, address)
    end
  end
end
