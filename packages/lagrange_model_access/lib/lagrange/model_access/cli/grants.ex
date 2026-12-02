defmodule Lagrange.ModelAccess.Cli.Grants do
  @moduledoc """
  The grants of the platform's own tools to a confined agent, served on its
  egress port. The tools are `Lagrange.Engine.Mcp`'s; a launch holds
  only a grant's token and the `--mcp-config` naming it.

  A grant's scope decides which tools its token lists:

  * `{:variant, variant_id, workspace}` -- `find_images`,
    `find_illustrations`, `generate_image` and `render`, which need keys or a
    browser the confined child must never hold, so the child asks and the
    platform acts.
  * `{:run, run_id, environment_id}` -- `generate_image`, `inspect_app` and
    `render`, which make images for and look at that environment's running
    application and nothing else, and the Coder's `test`, `generate`, `scaffold`,
    `install`, `set_setting` and `vendor_js`, which act on it.
  * `{:capture, page_id, workspace, widths, target, plan}` -- `compare`,
    which renders the capture adapter's page at `widths` and answers how
    near it is to the source, for one adaptation or step of one page.

  Served on the egress proxy rather than a second listener, since the proxy
  is the confined child's only outbound route; the proxy registered under
  `Lagrange.ModelAccess.Cli.Egress.server/0` answers `/mcp/<token>` requests itself.

  The token is the whole identity: each call names it in the path, and a
  revoked token is refused like any unknown path. Nothing a child sends is
  trusted to say which scope it is.

  Each tool has a per-grant ceiling counted here, not in the prompt. A call
  over it gets a sentence the agent can act on, never an error. The ceiling
  is the grant's scope's: `render` is six looks for a design and twelve for
  a build stage (`agents/FR-260`).

  A grant may be narrowed to an allowlist (`allow/2`): the platform tools
  the launch's resolved profile allows (`model-access/FR-027`). A tool off
  the list is not listed and cannot be called; each listed tool keeps its
  ceiling.

  A grant carries the time it was made, and a sweep every ten minutes
  revokes each grant older than a day with its counters (`model-access/FR-054`),
  so a crash that skips the revoke leaves no grant behind for long.
  """
  @moduledoc tier: :public
  use GenServer

  alias Lagrange.ModelAccess.Cli.Egress

  @table __MODULE__
  @lifetime_ms :timer.hours(24)
  @sweep_ms :timer.minutes(10)

  @ceilings %{
    variant: %{
      "find_images" => 12,
      "find_illustrations" => 10,
      "generate_image" => 6,
      "render" => 6,
      "save_template" => 5,
      "add_pages" => 3,
      "build_app" => 1
    },
    run: %{
      "generate_image" => 8,
      "inspect_app" => 12,
      "render" => 12,
      "test" => 8,
      "compile" => 12,
      "check" => 6,
      "generate" => 12,
      "scaffold" => 6,
      "install" => 4,
      "set_setting" => 8,
      "vendor_js" => 4
    },
    capture: %{"compare" => 3}
  }

  @type scope ::
          {:variant, variant_id :: String.t(), workspace :: String.t()}
          | {:run, run_id :: String.t(), environment_id :: String.t()}
          | {:run, run_id :: String.t(), environment_id :: String.t(), pipeline :: atom()}
          | {:capture, page_id :: String.t(), workspace :: String.t(), widths :: [pos_integer()],
             target :: map() | nil, plan :: map()}

  @typedoc "A grant; `:allow`, when present, is its allowlist of tool names."
  @type grant ::
          %{scope: :variant, variant_id: String.t(), workspace: String.t()}
          | %{
              required(:scope) => :run,
              required(:run_id) => String.t(),
              required(:environment_id) => String.t(),
              optional(:pipeline) => atom() | nil
            }
          | %{
              scope: :capture,
              page_id: String.t(),
              workspace: String.t(),
              widths: [pos_integer()],
              target: map() | nil,
              plan: map()
            }

  @doc false
  def start_link(opts \\ []),
    do: GenServer.start_link(__MODULE__, :ok, Keyword.put_new(opts, :name, __MODULE__))

  @impl GenServer
  def init(:ok) do
    :ets.new(@table, [:set, :public, :named_table, read_concurrency: true])
    Process.send_after(self(), :sweep, @sweep_ms)
    {:ok, %{}}
  end

  @impl GenServer
  def handle_info(:sweep, state) do
    sweep()
    Process.send_after(self(), :sweep, @sweep_ms)
    {:noreply, state}
  end

  @doc false
  @spec sweep(integer()) :: non_neg_integer()
  def sweep(now \\ System.monotonic_time(:millisecond)) do
    cutoff = now - @lifetime_ms

    expired =
      for {token, %{granted_at: at}} <- :ets.tab2list(@table),
          is_binary(token),
          at < cutoff,
          do: token

    Enum.each(expired, &revoke/1)
    length(expired)
  rescue
    ArgumentError -> 0
  end

  @doc "The per-grant ceiling on each tool a `scope`'s grant holds."
  @spec ceilings(:variant | :run | :capture) :: %{String.t() => pos_integer()}
  def ceilings(scope \\ :variant), do: Map.fetch!(@ceilings, scope)

  @doc """
  Grants one scope its tools. Returns the token its MCP configuration names, or
  `nil` when the registry is not running -- an agent without its tools is an
  agent, not a failed launch.
  """
  @spec grant(scope()) :: String.t() | nil
  def grant({:variant, variant_id, workspace})
      when is_binary(variant_id) and is_binary(workspace),
      do: insert(%{scope: :variant, variant_id: variant_id, workspace: workspace})

  def grant({:run, run_id, environment_id})
      when is_binary(run_id) and is_binary(environment_id),
      do: insert(%{scope: :run, run_id: run_id, environment_id: environment_id})

  def grant({:run, run_id, environment_id, pipeline})
      when is_binary(run_id) and is_binary(environment_id) and is_atom(pipeline),
      do:
        insert(%{
          scope: :run,
          run_id: run_id,
          environment_id: environment_id,
          pipeline: pipeline
        })

  def grant({:capture, page_id, workspace, widths, target, plan})
      when is_binary(page_id) and is_binary(workspace) and is_list(widths) and is_map(plan),
      do:
        insert(%{
          scope: :capture,
          page_id: page_id,
          workspace: workspace,
          widths: widths,
          target: target,
          plan: plan
        })

  @doc "`grant({:variant, variant_id, workspace})`."
  @spec grant(String.t(), String.t()) :: String.t() | nil
  def grant(variant_id, workspace), do: grant({:variant, variant_id, workspace})

  defp insert(grant) do
    token = token()
    :ets.insert(@table, {token, Map.put(grant, :granted_at, System.monotonic_time(:millisecond))})
    token
  rescue
    ArgumentError -> nil
  end

  @doc """
  Narrows the grant `token` names to the tools in `names` (`model-access/FR-027`).
  Replaces any earlier allowlist, so each call of a stage holds its own
  profile's. A missing grant or registry is `:ok`: an agent without its
  tools is an agent.

  `profiles`, the registry the launch read, is kept on the grant as
  `:profiles` so each tool's description is the prompt version that
  registry names (`Lagrange.Engine.Prompt.Fragment`); `nil` keeps the shipped
  text.
  """
  @spec allow(String.t() | nil, [String.t()], Lagrange.Engine.Profiles.Context.t() | nil) :: :ok
  def allow(token, names, profiles \\ nil)
  def allow(nil, _names, _profiles), do: :ok

  def allow(token, names, profiles) when is_binary(token) and is_list(names) do
    case lookup(token) do
      {:ok, grant} ->
        grant =
          grant
          |> Map.put(:allow, Enum.map(names, &to_string/1))
          |> Map.put(:profiles, profiles)

        :ets.insert(@table, {token, grant})
        :ok

      :error ->
        :ok
    end
  rescue
    ArgumentError -> :ok
  end

  @doc "Whether the grant's allowlist, if it has one, holds `tool`."
  @spec allows?(grant() | map(), String.t()) :: boolean()
  def allows?(%{allow: names}, tool) when is_list(names), do: tool in names
  def allows?(_grant, _tool), do: true

  @doc """
  Serves a stage's declared server `name` under `parent`, a grant's token or
  a token of the launch's own (`model-access/FR-074`): `/mcp/<parent>/<name>`
  answers with `forward`, a function from a request body to `{status, body}`.
  Revoking `parent` withdraws it. Answers the route's token, or `nil` when
  the registry is not running.
  """
  @spec serve(String.t(), String.t(), (binary() -> {pos_integer(), binary() | nil})) ::
          String.t() | nil
  def serve(parent, name, forward)
      when is_binary(parent) and is_binary(name) and is_function(forward, 1) do
    route = parent <> "/" <> name

    :ets.insert(
      @table,
      {route,
       %{
         scope: :server,
         parent: parent,
         forward: forward,
         granted_at: System.monotonic_time(:millisecond)
       }}
    )

    route
  rescue
    ArgumentError -> nil
  end

  @doc "A fresh token for a launch that serves declared servers with no grant."
  @spec token() :: String.t()
  def token, do: 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

  @doc "Withdraws a grant. Idempotent, and safe when no registry is running."
  @spec revoke(String.t() | nil) :: :ok
  def revoke(nil), do: :ok

  def revoke(token) when is_binary(token) do
    :ets.match_delete(@table, {{token, :_}, :_})
    :ets.match_delete(@table, {:_, %{parent: token}})
    :ets.delete(@table, token)
    :ok
  rescue
    ArgumentError -> :ok
  end

  @doc "Withdraws every grant a variant holds. Idempotent."
  @spec revoke_variant(String.t()) :: :ok
  def revoke_variant(variant_id), do: revoke_matching(%{variant_id: variant_id})

  @doc """
  Withdraws every grant a run holds. Idempotent. A stage whose worker was
  killed before its `after` ran leaves its grant behind, and the run's next
  stage clears it before granting its own.
  """
  @spec revoke_run(String.t()) :: :ok
  def revoke_run(run_id), do: revoke_matching(%{run_id: run_id})

  defp revoke_matching(pattern) do
    @table
    |> :ets.match({:"$1", pattern})
    |> Enum.each(fn [token] -> revoke(token) end)
  rescue
    ArgumentError -> :ok
  end

  @doc "The grant a token names, or `:error`."
  @spec lookup(String.t()) :: {:ok, grant()} | :error
  def lookup(token) when is_binary(token) do
    case :ets.lookup(@table, token) do
      [{^token, grant}] -> {:ok, grant}
      [] -> :error
    end
  rescue
    ArgumentError -> :error
  end

  @doc "Every grant held now, each with its `:scope` (`admin-console/FR-027`)."
  @spec held() :: [grant()]
  def held do
    for {token, grant} <- :ets.tab2list(@table),
        is_binary(token),
        Map.get(grant, :scope) != :server,
        do: grant
  rescue
    ArgumentError -> []
  end

  @doc """
  Counts one call of `tool` against the grant's ceiling. `:ok` while under
  it, `{:over, ceiling, left}` once it is spent, `left` mapping each other
  tool of the scope still under its ceiling to the calls it has left.
  """
  @spec spend(String.t(), String.t()) ::
          :ok | {:over, pos_integer(), %{String.t() => pos_integer()}}
  def spend(token, tool) do
    scope =
      case lookup(token) do
        {:ok, %{scope: scope}} -> scope
        :error -> :variant
      end

    ceilings = ceilings(scope)
    ceiling = Map.fetch!(ceilings, tool)
    used = :ets.update_counter(@table, {token, tool}, {2, 1}, {{token, tool}, 0})
    if used <= ceiling, do: :ok, else: {:over, ceiling, left(token, Map.delete(ceilings, tool))}
  end

  defp left(token, ceilings) do
    for {tool, ceiling} <- ceilings,
        left = ceiling - used(token, tool),
        left > 0,
        into: %{},
        do: {tool, left}
  end

  defp used(token, tool) do
    case :ets.lookup(@table, {token, tool}) do
      [{_key, used}] -> used
      [] -> 0
    end
  end

  # ⚠️ Above the proof's 900 s command ceiling, so a cold `compile` or `test`
  # answers instead of the CLI's 60 s default cutting it off.
  @tool_timeout 960_000

  @doc """
  The `--mcp-config` value for one grant, or `nil` when there is no grant or
  no proxy to serve it on.
  """
  @spec mcp_config(String.t() | nil) :: map() | nil
  def mcp_config(nil), do: nil

  def mcp_config(token) do
    case Egress.port() do
      nil ->
        nil

      port ->
        %{
          "mcpServers" => %{
            Lagrange.Config.product_slug() => %{
              "type" => "http",
              "url" => "http://127.0.0.1:#{port}/mcp/#{token}",
              "timeout" => @tool_timeout
            }
          }
        }
    end
  end
end
