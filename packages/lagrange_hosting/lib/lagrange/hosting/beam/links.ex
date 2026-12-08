defmodule Lagrange.Hosting.Beam.Links do
  @moduledoc """
  One `Lagrange.Hosting.Beam.Link` and one `ExSandbox.Mechanism.Gateway`
  client per available remote gateway, and the route that sends a sandbox's
  requests to the client of the gateway it is placed on (`sandbox/FR-337`).
  A remote gateway takes placements once its client's `hello` is answered
  (`ready_ids/0`), and only with an ex_sandbox whose client routes
  (`routing?/0`), and only after its workspace probe passes
  (`sandbox/FR-345`). A remote sandbox's address names the gateway's private
  address in place of its loopback (`address/2`). Each remote gateway also
  gets a link to its workspace service, and `Lagrange.Storage.Backend` gets
  `Lagrange.Hosting.Beam.WorkspaceHomes` as its home lookup (`sandbox/FR-1559`).
  """
  @moduledoc tier: :internal

  use Supervisor

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Beam.Admission
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Link
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.WorkspaceHomes
  alias Lagrange.Hosting.Beam.WorkspaceProbe
  alias Lagrange.Hosting.Workers.AwaitCapacity

  @registry Module.concat(__MODULE__, Registry)
  @links Module.concat(__MODULE__, Supervisor)

  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts \\ []), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl Supervisor
  def init(_opts) do
    :ets.new(__MODULE__, [:named_table, :public, :set])

    client = Application.get_env(:ex_sandbox, :gateway_client, [])

    Application.put_env(
      :ex_sandbox,
      :gateway_client,
      Keyword.merge(client, route: {__MODULE__, :route, []}, clients: {__MODULE__, :clients, []})
    )

    storage = Application.get_env(:lagrange_storage, Lagrange.Storage.Backend, [])

    Application.put_env(
      :lagrange_storage,
      Lagrange.Storage.Backend,
      Keyword.put_new(storage, :homes, Lagrange.Hosting.Beam.WorkspaceHomes)
    )

    Supervisor.init(
      [
        {Registry, keys: :unique, name: @registry},
        {DynamicSupervisor, name: @links, strategy: :one_for_one},
        Supervisor.child_spec({Task, &open_available/0}, id: :open, restart: :temporary)
      ],
      strategy: :rest_for_one
    )
  end

  @doc "Whether the pinned ex_sandbox client routes requests between gateways."
  @spec routing?() :: boolean()
  def routing? do
    Keyword.get_lazy(config(), :routing, fn ->
      Code.ensure_loaded?(ExSandbox.Mechanism.Gateway) and
        function_exported?(ExSandbox.Mechanism.Gateway, :request_on, 4)
    end)
  end

  @doc "Opens the link and the client of a remote `gateway`; the local one has none."
  @spec open(Gateway.t()) :: :ok
  def open(%Gateway{launch_target: nil}), do: :ok

  def open(%Gateway{id: id, launch_target: target} = gateway) do
    if routing?() and Process.whereis(@links) do
      path = Link.path(id)
      start(Link, {target, path, name(:link, id)})

      start(
        Link,
        {target, Link.path(id, :workspace), name(:workspace, id), ["connect", "workspace"]}
      )

      start(
        ExSandbox.Mechanism.Gateway,
        socket_path: path,
        name: name(:client, id),
        on_hello: {__MODULE__, :hello, [gateway]}
      )
    end

    :ok
  end

  @doc false
  def hello(_info, %Gateway{id: gateway_id} = gateway) do
    probe = Keyword.get(config(), :workspace_probe, WorkspaceProbe)

    case probe.run(name(:client, gateway_id), gateway_id) do
      :ok ->
        :ets.insert(__MODULE__, {gateway_id})
        serves_workspaces(gateway_id)
        Logger.info("hosting: the remote gateway #{gateway_id} answered its link")
        AwaitCapacity.wake()

      {:error, reason} ->
        refuse(gateway, reason)
    end
  end

  defp refuse(%Gateway{id: gateway_id} = gateway, reason) do
    Logger.error(
      "hosting: the remote gateway #{gateway_id} failed its workspace probe and is taken " <>
        "out of service: #{inspect(reason)}"
    )

    Admission.take_out(gateway, :probe_failed)

    if :ets.whereis(__MODULE__) != :undefined do
      :ets.delete(__MODULE__, gateway_id)
      :ets.delete(__MODULE__, {:workspace_service, gateway_id})
    end

    if Process.whereis(@registry) do
      for kind <- [:client, :link, :workspace],
          [{pid, _value}] <- [Registry.lookup(@registry, {kind, gateway_id})],
          do: DynamicSupervisor.terminate_child(@links, pid)
    end

    :ok
  end

  @doc """
  The unix socket of the link to remote gateway `gateway_id`'s workspace
  service (`sandbox/FR-1559`), the transport `Lagrange.Storage.Backend.Gateway`
  connects through.
  """
  @spec workspace_socket(String.t()) :: {:ok, String.t()} | {:error, :no_link}
  def workspace_socket(gateway_id) do
    with pid when is_pid(pid) <- Process.whereis(@registry),
         [{_pid, _value}] <- Registry.lookup(@registry, {:workspace, gateway_id}) do
      {:ok, Link.path(gateway_id, :workspace)}
    else
      _ -> {:error, :no_link}
    end
  end

  defp serves_workspaces(gateway_id) do
    if WorkspaceHomes.served?(gateway_id) do
      :ets.insert(__MODULE__, {{:workspace_service, gateway_id}, true})
    else
      :ets.delete(__MODULE__, {:workspace_service, gateway_id})

      Logger.warning(
        "hosting: the remote gateway #{gateway_id} has no workspace service; " <>
          "its sandboxes reach their workspaces on this host"
      )
    end
  end

  @doc """
  Whether remote gateway `gateway_id`'s workspace service answered on its
  last `hello` (`sandbox/FR-1559`).
  """
  @spec workspace_service?(String.t()) :: boolean()
  def workspace_service?(gateway_id) do
    case Keyword.fetch(config(), :workspace_services) do
      {:ok, ids} ->
        gateway_id in ids

      :error ->
        :ets.whereis(__MODULE__) != :undefined and
          :ets.member(__MODULE__, {:workspace_service, gateway_id})
    end
  end

  @doc "The remote gateways whose client has answered `hello`."
  @spec ready_ids() :: [String.t()]
  def ready_ids do
    Keyword.get_lazy(config(), :ready, fn ->
      if :ets.whereis(__MODULE__) == :undefined,
        do: [],
        else: :ets.select(__MODULE__, [{{:"$1"}, [], [:"$1"]}])
    end)
  end

  @doc "Whether `sandbox_id` is placed on a remote gateway."
  @spec remote?(String.t()) :: boolean()
  def remote?(sandbox_id), do: remote_gateway(sandbox_id) != nil

  @doc false
  def route(sandbox_id) do
    case remote_gateway(sandbox_id) do
      nil -> nil
      %Gateway{id: id} -> name(:client, id)
    end
  end

  @doc false
  def clients do
    if Process.whereis(@registry),
      do:
        for(
          id <- Registry.select(@registry, [{{{:client, :"$1"}, :_, :_}, [], [:"$1"]}]),
          do: name(:client, id)
        ),
      else: []
  end

  @doc """
  The address a sandbox answers at from this host: a remote sandbox's
  loopback address names its gateway's host instead.
  """
  @spec address(String.t(), {:ok, term()} | {:error, term()}) :: {:ok, term()} | {:error, term()}
  def address(sandbox_id, {:ok, "127.0.0.1:" <> port} = local) do
    case remote_gateway(sandbox_id) do
      nil -> local
      %Gateway{launch_target: target} -> {:ok, host(target) <> ":" <> port}
    end
  end

  def address(_sandbox_id, answer), do: answer

  defp host(target), do: target |> String.split("@") |> List.last()

  defp remote_gateway(sandbox_id) do
    Placement
    |> Ash.Query.filter(
      sandbox_id == ^to_string(sandbox_id) and active == true and
        not is_nil(gateway.launch_target)
    )
    |> Ash.Query.load(:gateway)
    |> Ash.Query.limit(1)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %Placement{gateway: gateway}} -> gateway
      _none -> nil
    end
  end

  defp open_available do
    Gateway
    |> Ash.Query.filter(status == :available and not is_nil(launch_target))
    |> Ash.read!(authorize?: false)
    |> Enum.each(&open/1)
  end

  defp start(module, arg) do
    case DynamicSupervisor.start_child(@links, {module, arg}) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
      error -> Logger.error("hosting: #{inspect(module)} did not start: #{inspect(error)}")
    end
  end

  defp name(kind, id), do: {:via, Registry, {@registry, {kind, id}}}

  defp config, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
end
