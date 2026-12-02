defmodule Lagrange.ModelAccess.Cli.Servers do
  @moduledoc """
  A launch's declared MCP servers (`model-access/FR-073`, `FR-074`): each
  started for the invocation by its own `Servers.Owner`, served on the egress
  proxy at `/mcp/<token>/<name>` under the launch's token, and stopped with
  it.

  The confinement mechanism is `ExSandbox.Hardening.Confinement` unless
  `config :lagrange_engine, Lagrange.Engine.Roles.Model, server_confinement:`
  names another module with `confine/2`.
  """
  @moduledoc tier: :internal

  alias Lagrange.ModelAccess.Cli.Egress
  alias Lagrange.ModelAccess.Cli.Grants
  alias Lagrange.ModelAccess.Cli.Servers.Owner

  @server_timeout 960_000

  @type opened :: %{
          token: String.t(),
          servers: [
            %{name: String.t(), route: String.t() | nil, owner: pid(), timeout: pos_integer()}
          ]
        }

  @doc "The module whose `confine/2` confines a declared server."
  @spec confinement() :: module()
  def confinement do
    Keyword.get(
      Lagrange.ModelAccess.Cli.Invoke.config(),
      :server_confinement,
      ExSandbox.Hardening.Confinement
    )
  end

  @doc """
  Starts each of `modules` under `token` for one invocation. A server that
  cannot be confined or started stops those already started and answers
  `{:error, {:mcp_server_unavailable, name, sentence}}`, before any model call.
  """
  @spec open([module()], String.t(), map(), module()) ::
          {:ok, opened()} | {:error, {:mcp_server_unavailable, String.t(), String.t()}}
  def open(modules, token, context, confinement \\ confinement()) do
    Enum.reduce_while(modules, {:ok, %{token: token, servers: []}}, fn module, {:ok, opened} ->
      name = module.name()
      spec = module.spec(context)

      case Owner.start(name, spec, confinement) do
        {:ok, owner} ->
          server = %{
            name: name,
            owner: owner,
            route: Grants.serve(token, name, &Owner.forward(owner, &1)),
            timeout: Map.get(spec, :timeout, @server_timeout)
          }

          {:cont, {:ok, %{opened | servers: opened.servers ++ [server]}}}

        {:error, {_kind, name, sentence}} ->
          _ = close(opened)
          {:halt, {:error, {:mcp_server_unavailable, name, sentence}}}
      end
    end)
  end

  @doc "Stops every server `opened` holds and withdraws its route; answers their records."
  @spec close(opened()) :: [map()]
  def close(%{servers: servers}) do
    for server <- servers do
      record = Owner.stop(server.owner)
      if server.route, do: Grants.revoke(server.route)
      %{record | name: server.name}
    end
  end

  @doc """
  The `mcpServers` entries for `opened`, one per server, each with its own URL
  on the egress proxy; `%{}` when no proxy runs.
  """
  @spec entries(opened()) :: %{String.t() => map()}
  def entries(%{servers: servers}) do
    case Egress.port() do
      nil ->
        %{}

      port ->
        for %{route: route} = server <- servers, route != nil, into: %{} do
          {server.name,
           %{
             "type" => "http",
             "url" => "http://127.0.0.1:#{port}/mcp/#{route}",
             "timeout" => server.timeout
           }}
        end
    end
  end

  @doc "Each server's name and its route token, for the `:api` loop."
  @spec routes(opened()) :: [{String.t(), String.t()}]
  def routes(%{servers: servers}),
    do: for(%{route: route} = server <- servers, route != nil, do: {server.name, route})

  @doc """
  The boot check (`model-access/FR-074`): a warning naming each declared
  server when this host cannot confine one, `:ok` otherwise. The release
  starts either way.
  """
  @spec check([module()], module()) :: :ok | {:warn, String.t()}
  def check(
        modules \\ Lagrange.Engine.StageTools.declared_servers(),
        confinement \\ confinement()
      )

  def check([], _confinement), do: :ok

  def check(modules, confinement) do
    probe = System.tmp_dir!()

    case confinement.confine({"/bin/sh", ["-c", "true"]}, permit_path: probe, egress: :none) do
      {:error, {:cannot_enforce, capability, _detail}} ->
        names = Enum.map_join(modules, ", ", & &1.name())

        {:warn,
         "this host cannot confine the declared tool servers #{names} (#{capability}); " <>
           "a step that needs one will end as unavailable"}

      _able ->
        :ok
    end
  end
end
