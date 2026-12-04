defmodule Lagrange.Hosting.GatewayAdoption do
  @moduledoc """
  Moves the sandboxes the platform launched itself to a gateway that just
  started, without a platform deploy (`deployment/FR-225`). The gateway step
  runs it through `Lagrange.Hosting.Extension.adopt_gateway/1`.

  Every running sandbox whose stack resolves to the platform's own mechanism
  is stopped first, so the gateway client's `hello` pass
  (`Lagrange.Hosting.BootRecovery.on_hello/1`) never finds one still running
  beside its relaunch. Then the client starts as the boot path starts it, and
  each sandbox is relaunched through an owed start, one at a time, each given
  `:start_timeout_ms` (default 120 s) to leave `starting`.
  """

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.Lifecycle
  alias Lagrange.Hosting.Registry
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Tenancy.Tenant

  @start_timeout_ms 120_000
  @poll_ms 2_000

  @type report :: %{
          moved: non_neg_integer(),
          found: non_neg_integer(),
          unmoved: [String.t()],
          summary: String.t()
        }

  @doc """
  Moves the platform's running sandboxes to the gateway at `socket_path`.

  Options: `:from`, the mechanism the platform launched them with (default
  `ExSandbox.Mechanism.Beam`); `:start_client`, the 1-arity function that
  starts the gateway client (default: under this module's supervisor);
  `:request`, the 2-arity function that queues an owed start (default
  `ColdStartWorker.request/2`); `:start_timeout_ms` and `:poll_ms`.
  """
  @spec run(String.t(), keyword()) :: report()
  def run(socket_path, opts \\ []) do
    from = Keyword.get(opts, :from, ExSandbox.Mechanism.Beam)
    found = if Registry.gateway_socket(), do: [], else: launched_by(from)
    stopped = Enum.flat_map(found, &stop/1)
    :ok = Keyword.get(opts, :start_client, &start_client/1).(socket_path)
    Enum.each(stopped, &relaunch(&1, opts))
    report(found, stopped)
  end

  @doc false
  def child_spec(_opts),
    do: DynamicSupervisor.child_spec(strategy: :one_for_one, name: __MODULE__)

  defp launched_by(from) do
    Enum.flat_map(owners(), fn owner ->
      SandboxRecord
      |> Ash.Query.filter(state == :running and not is_nil(mechanism))
      |> Ash.read!(actor: Actor.for_tenant_id(owner))
      |> Enum.filter(&(Registry.fetch(&1.mechanism) == {:ok, from}))
    end)
  end

  defp owners do
    Tenant
    |> Ash.Query.select([:id])
    |> Ash.read!(actor: Actor.platform())
    |> Enum.map(& &1.id)
  end

  defp stop(record) do
    case Lifecycle.stop_sandbox(record,
           reason: :moved,
           operation_detail: "moved to the sandbox gateway"
         ) do
      {:ok, stopped} ->
        [stopped]

      {:error, reason} ->
        Logger.error("gateway adoption: sandbox #{record.id} was not stopped: #{inspect(reason)}")
        []
    end
  end

  defp start_client(socket_path) do
    client = Lagrange.Config.get_env(:ex_sandbox, :gateway_client, [])

    Application.put_env(
      :ex_sandbox,
      :gateway_client,
      Keyword.put(client, :socket_path, socket_path)
    )

    children = [
      {ExSandbox.Mechanism.Gateway,
       socket_path: socket_path, on_hello: {Lagrange.Hosting.BootRecovery, :on_hello, []}},
      Lagrange.Hosting.Beam.Links
    ]

    Enum.each(children, fn child ->
      case DynamicSupervisor.start_child(__MODULE__, child) do
        {:ok, _pid} -> :ok
        {:error, {:already_started, _pid}} -> :ok
      end
    end)
  end

  defp relaunch(record, opts) do
    request = Keyword.get(opts, :request, &ColdStartWorker.request/2)
    actor = Actor.for_tenant_id(record.owner_ref)

    with {:ok, _starting} <-
           Ash.update(record, %{}, action: :mark_starting, actor: actor),
         {:ok, _job} <- request.(record.environment_ref, priority: 3, owed: true, pin: true) do
      deadline =
        System.monotonic_time(:millisecond) +
          Keyword.get(opts, :start_timeout_ms, @start_timeout_ms)

      await(record.id, actor, deadline, Keyword.get(opts, :poll_ms, @poll_ms))
    else
      {:error, reason} ->
        Logger.error(
          "gateway adoption: sandbox #{record.id} was not relaunched: #{inspect(reason)}"
        )
    end
  end

  defp await(id, actor, deadline, poll_ms) do
    case Ash.get(SandboxRecord, id, actor: actor) do
      {:ok, %{state: :starting}} ->
        if System.monotonic_time(:millisecond) < deadline do
          Process.sleep(poll_ms)
          await(id, actor, deadline, poll_ms)
        end

      _settled ->
        :ok
    end
  end

  defp report(found, stopped) do
    running =
      stopped
      |> Enum.group_by(& &1.owner_ref, & &1.id)
      |> Enum.flat_map(fn {owner, ids} ->
        SandboxRecord
        |> Ash.Query.filter(id in ^ids and state == :running)
        |> Ash.Query.select([:id])
        |> Ash.read!(actor: Actor.for_tenant_id(owner))
      end)
      |> MapSet.new(& &1.id)

    unmoved = for record <- found, not MapSet.member?(running, record.id), do: record.id
    moved = MapSet.size(running)
    named = if unmoved == [], do: "", else: "; not moved: " <> Enum.join(unmoved, " ")

    %{
      moved: moved,
      found: length(found),
      unmoved: unmoved,
      summary: "moved #{moved} of #{length(found)}" <> named
    }
  end
end
