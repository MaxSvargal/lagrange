defmodule Lagrange.ModelAccess.Cli.Invoke do
  @moduledoc """
  One delegated call: the options it launches with, and the metering around it.

    * `opts/2` -- fills every launch's environment: the caller's `:env`, the
      thinking pin, then platform credentials for names the caller left open.
      `nil` and `""` never reach the port, since the CLI reads `""` as a
      failing credential rather than none.
    * `with_provider/2` -- turns a launch's `:provider` into its environment.
    * `invoke_metered/5` -- launches through a driver and meters the call.
  """
  @moduledoc tier: :public

  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Api.TenantKey
  alias Lagrange.ModelAccess.Cli.Args
  alias Lagrange.ModelAccess.Cli.Driver
  alias Lagrange.ModelAccess.Cli.Egress
  alias Lagrange.ModelAccess.Cli.Fallback
  alias Lagrange.ModelAccess.Cli.Env
  alias Lagrange.ModelAccess.Cli.Grants
  alias Lagrange.ModelAccess.Cli.Interruption
  alias Lagrange.ModelAccess.Cli.Servers
  alias Lagrange.ModelAccess.Credentials
  alias Lagrange.ModelAccess.Providers

  # ⚠️ The config key stays `Lagrange.Engine.Roles.Model` (a public surface); named by
  # segments so this is not a reference from ModelAccess into Agents.
  @model_config Module.concat(~w(Lagrange Engine Roles Model))

  # ⚠️ Thinking off: the first content delta arrives in about 1.6 s instead of
  # 45 s. A positive value switches thinking on rather than capping it, so `0`
  # is the only bound. Pinned last so no caller can raise it.
  @thinking_pin [{"MAX_THINKING_TOKENS", "0"}]

  # Dev-only forwarding of the operator's own token; caller `:env` entries win.
  # ⚠️ `ANTHROPIC_API_KEY` is never forwarded, so a key exported for another
  # tool cannot pay for this platform's runs.
  @dev_credential_env_vars Env.dev_credential_env_names()

  @test_credential_env_vars Application.compile_env(
                              :lagrange_engine,
                              [@model_config, :integration_credential_env],
                              []
                            )

  # ⚠️ The child gets an empty `HOME` and environment, so without this list
  # every `:prod` run is `:unauthenticated`. Not gated on `dev_ambient_credentials?`.
  @operator_credential_env_vars Application.compile_env(
                                  :lagrange_engine,
                                  [@model_config, :operator_credential_env],
                                  []
                                )

  @ambient_credential_env_vars Enum.uniq(@dev_credential_env_vars ++ @test_credential_env_vars)

  @doc """
  The names this build forwards as the operator credential.

  Exposed separately from `credentials_from_env/1` because a build property can
  only be asserted negatively from a build that lacks it.
  """
  @spec operator_credential_env_names() :: [String.t()]
  def operator_credential_env_names, do: @operator_credential_env_vars

  @doc """
  Reads a list of variable NAMES out of this VM's environment into `:env` pairs.

  An unset or empty variable is dropped: the CLI treats `""` as a failing
  credential, so an unprovisioned host would report a harness auth failure
  instead of `:unauthenticated`.
  """
  @spec credentials_from_env([String.t()]) :: [{String.t(), String.t()}]
  def credentials_from_env(names) when is_list(names) do
    names
    |> Enum.map(&{&1, Credentials.get(&1)})
    |> Enum.reject(fn {_key, value} -> is_nil(value) or value == "" end)
  end

  defp dev_ambient_credentials(names) do
    if Keyword.get(config(), :dev_ambient_credentials?, false) do
      names
      |> Enum.map(&{&1, Credentials.get(&1)})
      |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    else
      []
    end
  end

  @doc """
  The options a launch runs with: `opts` with its `:env` filled.

  `sources` is a keyword of `{name, value}` lists -- `:operator`, `:ambient`
  and `:build`, in that order of preference -- which `credential_sources/0`
  reads from this VM. Pure.

    * The caller's `:env` wins over platform credentials; a name set twice
      keeps its last value.
    * `thinking: :off` is popped and pinned as `MAX_THINKING_TOKENS=0`.
    * `platform_credentials: false` is popped and leaves the platform's
      credential variables off the launch (a launch on a tenant's own key).
    * `nil` or `""` values are dropped (see `credentials_from_env/1`).

  `:env` is always written. A `:tool_grant` is popped and becomes the
  launch's `:mcp_config` and egress confinement.

  `invoke_metered/5` also reads `:mcp_servers`, the stage's declared
  server modules, and `:mcp_context`: it starts each for the call, puts it
  beside the grant, and stops it after (`model-access/FR-073`, `FR-074`).
  """
  @spec opts(keyword(), keyword()) :: keyword()
  def opts(opts, sources) when is_list(opts) and is_list(sources) do
    {thinking, opts} = Keyword.pop(opts, :thinking)
    {grant, opts} = Keyword.pop(opts, :tool_grant)
    {platform?, opts} = Keyword.pop(opts, :platform_credentials, true)
    opts = with_tool_grant(opts, grant)

    caller =
      opts
      |> Keyword.get(:env, [])
      |> Enum.reject(&blank?/1)
      |> last_value_wins()
      |> pin_thinking(thinking)

    platform =
      sources
      |> platform_credentials(platform?)
      |> Enum.uniq_by(&name/1)

    Keyword.put(opts, :env, Env.merge_credentials(caller, platform))
  end

  @doc """
  The credential variable NAMES a launch with `opts` and `sources` carries.

  What `opts/2` would put in `:env`, narrowed to the names the harness
  authenticates from (`Cli.Env.credential_env_names/0`) and with no values:
  metering reads which credential funded a run from the names alone.
  """
  @spec injected_credentials(keyword(), keyword()) :: [String.t()]
  def injected_credentials(opts, sources) when is_list(opts) and is_list(sources) do
    caller = opts |> Keyword.get(:env, []) |> Enum.reject(&blank?/1)
    platform = platform_credentials(sources, Keyword.get(opts, :platform_credentials, true))

    (caller ++ platform)
    |> Enum.map(&name/1)
    |> Enum.filter(&(&1 in Env.credential_env_names()))
    |> Enum.uniq()
  end

  @doc """
  The credentials this build may forward, read from this VM's environment now.

    * `:operator` -- the production channel, unconditional.
    * `:ambient` -- the `:dev` and `:integration_cli` conveniences, only while
      `:dev_ambient_credentials?` is on.
    * `:build` -- `Cli.Env.dev_credential_env/0`, `[]` on every build but
      `:dev`.
  """
  @spec credential_sources() :: keyword([{String.t(), String.t()}])
  def credential_sources do
    credential_sources(
      operator: @operator_credential_env_vars,
      ambient: @ambient_credential_env_vars,
      build: Env.dev_credential_env_names()
    )
  end

  @doc false
  @spec credential_sources(keyword([String.t()])) :: keyword([{String.t(), String.t()}])
  def credential_sources(names) when is_list(names) do
    [
      operator: credentials_from_env(Keyword.get(names, :operator, [])),
      ambient: dev_ambient_credentials(Keyword.get(names, :ambient, [])),
      build: Env.dev_credential_env(Keyword.get(names, :build, []))
    ]
  end

  @doc """
  The module every launch goes through: `Lagrange.ModelAccess.Cli` unless
  `config :lagrange_engine, Lagrange.Engine.Roles.Model, delegated_driver:`
  names another (`platform/FR-085`). The one reader of this key.
  """
  @spec driver() :: module() | nil
  def driver, do: Keyword.get(config(), :delegated_driver, Lagrange.ModelAccess.Cli)

  @doc """
  The operator's launch configuration, `config :lagrange_engine,
  Lagrange.Engine.Roles.Model`.
  """
  @spec config() :: keyword()
  def config, do: Lagrange.Engine.Config.of(@model_config)

  @doc """
  Puts a stage's launch values on `opts`: `:resume_session_id`,
  `:session_id`, `:effort` and `:tool_grant`, each as its caller read it
  from the stage (`nil` for none).

  `:session_id` is dropped when `:resume_session_id` is set: both would ask
  the harness for two conversations at once. A value already on `opts` wins.
  """
  @spec put_stage(keyword(), keyword()) :: keyword()
  def put_stage(opts, stage) when is_list(opts) and is_list(stage) do
    stage = Enum.reject(stage, fn {_key, value} -> is_nil(value) end)

    stage =
      if Keyword.has_key?(stage, :resume_session_id),
        do: Keyword.delete(stage, :session_id),
        else: stage

    Enum.reduce(stage, opts, fn {key, value}, acc -> Keyword.put_new(acc, key, value) end)
  end

  # ⚠️ A tool-granted stage reads visitor-writable text, so it is confined to the
  # egress proxy to close an exfiltration path. No token or proxy, no grant.
  defp with_tool_grant(opts, token), do: with_mcp_config(opts, grant_entries(token))

  # `model-access/FR-073`: the grant's entry and the declared servers' in one
  # map, the one writer of `:mcp_config`; confined whenever it names any.
  defp with_mcp_config(opts, servers) when map_size(servers) == 0, do: opts

  defp with_mcp_config(opts, servers),
    do: opts |> Keyword.put(:mcp_config, %{"mcpServers" => servers}) |> Egress.confine()

  # ⚠️ `platform?: false` is a launch that carries the credential of whoever it
  # runs for: the platform's own credential variables stay off it, so the
  # harness has one credential to authenticate from and one funder to name.
  defp platform_credentials(sources, platform?) do
    credentials =
      [:operator, :ambient, :build]
      |> Enum.flat_map(&Keyword.get(sources, &1, []))
      |> Enum.reject(&blank?/1)

    if platform?,
      do: credentials,
      else: Enum.reject(credentials, &(name(&1) in Env.credential_env_names()))
  end

  defp pin_thinking(env, :off), do: pinned(env, @thinking_pin)
  defp pin_thinking(env, _unset), do: env

  defp pinned(env, pins) do
    names = Enum.map(pins, &name/1)
    Enum.reject(env, &(name(&1) in names)) ++ pins
  end

  defp last_value_wins(env) do
    env |> Enum.reverse() |> Enum.uniq_by(&name/1) |> Enum.reverse()
  end

  defp blank?({_name, value}), do: is_nil(value) or value == ""
  defp blank?(_other), do: false

  defp name({name, _value}), do: to_string(name)
  defp name(other), do: other

  @typedoc """
  What `invoke_metered/5` answers, after it has metered it.

    * `{:ok, invocation}` -- the whole turn; metered `:completed`.
    * `{:interrupted, reason, events}` -- the harness launched and died,
      carrying what it emitted; metered `{:interrupted, reason}`.
    * `{:error, reason}` -- a bare failure the driver did not classify as a
      pre-launch refusal, so it may have launched; metered
      `{:interrupted, reason}` with no events, which records a gap.
    * `{:refused, reason}` -- nothing was launched: the driver classified the
      reason as a pre-launch refusal, no driver is configured (`:no_driver`),
      or the invocation's paths could not be resolved. Metered nothing.

  `{:error, _}` and `{:interrupted, _, _}` stay apart because callers answer
  them differently.
  """
  @type metered ::
          {:ok, Driver.invocation()}
          | {:interrupted, term(), [Lagrange.Engine.Harness.Event.t()]}
          | {:error, term()}
          | {:refused, term()}

  @doc """
  Launches one delegated call through `driver` and meters what it consumed,
  the one place that does both.

  `invocation` is the paths map `invoke/3` takes, or a zero-arity function
  answering `{:ok, paths} | {:error, reason}`; a failed lookup is a refusal.

  An unclassified failure records a gap: a driver without
  `pre_launch_refusal?/1` may have launched. A metering fault is logged,
  never raised into the call.

  `opts[:backend]` is the tier's kind (`model-access/FR-051`): `:api` runs
  `Lagrange.ModelAccess.Api` whatever `driver` is.

  `opts[:fallback]`, or the `:tier`'s binding in `Cli.Args.fallback/1`, is a
  binding on the other harness kind that serves when the tier's own kind is
  unavailable or refuses before its first tool call (`Cli.Fallback`).

  A launch for a tenant that holds an active key for the provider runs on
  that key on the `:api` kind, whatever its tier binds, and is metered as the
  tenant's: an API key is never given to the CLI. When the provider refuses
  it, the credential is retired, the refused attempt is not metered, and the
  launch is made once more on the platform's credential and the tier's kind
  (`Api.TenantKey`).
  """
  @spec invoke_metered(
          module() | nil,
          String.t() | [map()],
          Driver.paths() | (-> {:ok, Driver.paths()} | {:error, term()}),
          keyword(),
          map()
        ) :: metered()
  def invoke_metered(driver, prompt, invocation, opts, attribution)

  def invoke_metered(nil, _prompt, _invocation, _opts, _attribution),
    do: {:refused, :no_driver}

  def invoke_metered(driver, prompt, invocation, opts, attribution) when is_atom(driver) do
    {tier, opts} = Keyword.pop(opts, :tier)
    {fallback, opts} = Keyword.pop_lazy(opts, :fallback, fn -> Args.fallback(tier) end)
    launch = &launch_metered(driver, prompt, invocation, &1, attribution)

    if is_list(fallback) and Keyword.get(opts, :backend) != :api,
      do: Fallback.invoke(launch, driver, opts, fallback),
      else: launch.(opts)
  end

  defp launch_metered(driver, prompt, invocation, opts, attribution) do
    {driver, opts} = bound(driver, opts)
    opts = with_provider(opts)

    key =
      if Env.credential_supplied?(Keyword.get(opts, :env, [])),
        do: :none,
        else: TenantKey.hold(opts, attribution)

    with :ok <- launchable(driver, opts, key),
         {:ok, paths} <- resolve(invocation) do
      launch(driver, prompt, paths, opts, attribution, key)
    else
      {:error, reason} -> {:refused, reason}
    end
  end

  # `model-access/FR-051`: the tier's `backend:` picks the kind; nothing else does.
  defp bound(driver, opts) do
    case Keyword.pop(opts, :backend) do
      {:api, opts} -> {Api, opts}
      {_delegated, opts} -> {driver, opts}
    end
  end

  defp launchable(Api = driver, opts, :none) do
    case Keyword.has_key?(opts, :api_key) or Keyword.has_key?(opts, :api_provider) or
           driver.availability() do
      %Lagrange.ModelAccess.Backend.Availability{available?: false} = unavailable ->
        {:error, unavailable}

      _able ->
        :ok
    end
  end

  defp launchable(_driver, _opts, _key), do: :ok

  # The organization's own key first, when it holds one and the launch names
  # no credential of its own; the platform's credential otherwise, and after a
  # key the provider refuses (`model-access/FR-039`, `FR-040`).
  defp launch(driver, prompt, paths, opts, attribution, {:ok, key}),
    do: launch_keyed(driver, prompt, paths, opts, attribution, key)

  defp launch(driver, prompt, paths, opts, attribution, :none),
    do: launch_platform(driver, prompt, paths, opts, attribution)

  defp launch_keyed(driver, prompt, paths, opts, attribution, key) do
    {answer, injected} = run(Api, prompt, paths, TenantKey.keyed(opts, key))

    if TenantKey.refused?(answer) do
      :ok = TenantKey.retire(key)
      launch_platform(driver, prompt, paths, TenantKey.relaunch(opts), attribution)
    else
      metered(answer, Api, {Map.put(attribution, :injected_as, :tenant), injected})
    end
  end

  defp launch_platform(driver, prompt, paths, opts, attribution) do
    {answer, injected} = run(driver, prompt, paths, opts)
    metered(answer, driver, {attribution, injected})
  end

  defp run(driver, prompt, paths, opts) do
    injected = injected_credentials(opts, credential_sources())

    # ⚠️ Applied before the driver, so a driver double sees the CLI's config.
    # A caller's own `:mcp_config` is dropped: the stage's grant and declared
    # servers are the whole of it (`model-access/FR-027/S3`).
    {grant, opts} = Keyword.pop(opts, :tool_grant)
    {modules, opts} = Keyword.pop(opts, :mcp_servers)
    {context, opts} = Keyword.pop(opts, :mcp_context)
    opts = Keyword.delete(opts, :mcp_config)

    context =
      Map.merge(context || %{}, %{workspace: paths[:cwd], storage_path: paths[:storage_path]})

    case Servers.open(modules || [], grant || Grants.token(), context) do
      {:ok, opened} ->
        answer =
          try do
            driver.invoke(prompt, paths, granted(driver, opts, grant, opened))
          catch
            kind, reason ->
              _ = Servers.close(opened)
              :erlang.raise(kind, reason, __STACKTRACE__)
          end

        {recorded(answer, Servers.close(opened)), injected}

      {:error, unavailable} ->
        {{:refused, unavailable}, injected}
    end
  end

  defp recorded({:ok, invocation}, [_ | _] = servers) when is_map(invocation),
    do: {:ok, Map.put(invocation, :servers, servers)}

  defp recorded(answer, _servers), do: answer

  # ⚠️ The `:api` loop calls the grant's tools in process, so it keeps the token,
  # and reaches each declared server through its route.
  defp granted(Api, opts, grant, opened) do
    opts = if is_binary(grant), do: Keyword.put(opts, :tool_grant, grant), else: opts

    case Servers.routes(opened) do
      [] -> opts
      routes -> Keyword.put(opts, :mcp_servers, routes)
    end
  end

  defp granted(_driver, opts, grant, opened),
    do: with_mcp_config(opts, Map.merge(grant_entries(grant), Servers.entries(opened)))

  defp grant_entries(token) do
    case is_binary(token) && Grants.mcp_config(token) do
      %{"mcpServers" => servers} -> servers
      _none -> %{}
    end
  end

  @doc """
  `opts` with its `:provider` popped and that provider's environment
  (`Providers.env/2`) put before the caller's `:env`, which wins; `:openai`
  becomes `kind: :codex_cli`. A launch with no `:provider` is returned as it is.
  """
  @spec with_provider(keyword(), Providers.getenv()) :: keyword()
  def with_provider(opts, getenv \\ &Credentials.get/1) when is_list(opts) do
    case Keyword.pop(opts, :provider) do
      {:openai, opts} ->
        Keyword.put_new(opts, :kind, :codex_cli)

      {nil, opts} ->
        opts

      {:openai_compatible, opts} ->
        Keyword.put(opts, :api_provider, Api.Provider.OpenAICompatible)

      {provider, opts} ->
        case Providers.env(provider, getenv) do
          [] -> opts
          env -> Keyword.update(opts, :env, env, &(env ++ &1))
        end
    end
  end

  defp resolve(fun) when is_function(fun, 0), do: fun.()
  defp resolve(%{} = paths), do: {:ok, paths}

  # A declared server the host cannot confine: nothing was launched or charged.
  defp metered({:refused, _reason} = refused, _driver, _metering), do: refused

  defp metered({:ok, %{events: events}} = ok, driver, metering) do
    meter(driver, metering, events, :completed)
    ok
  end

  defp metered({:error, %Interruption{reason: reason, events: events}}, driver, metering) do
    meter(driver, metering, events, {:interrupted, reason})
    {:interrupted, reason, events}
  end

  defp metered({:error, reason}, driver, metering) do
    if pre_launch_refusal?(driver, reason) do
      {:refused, reason}
    else
      meter(driver, metering, [], {:interrupted, reason})
      {:error, reason}
    end
  end

  defp pre_launch_refusal?(driver, reason) do
    Code.ensure_loaded?(driver) and function_exported?(driver, :pre_launch_refusal?, 1) and
      driver.pre_launch_refusal?(reason)
  end

  defp meter(Api, {attribution, _injected}, events, outcome),
    do: Lagrange.ModelAccess.Consumption.record_api(attribution, events, outcome)

  defp meter(_driver, {attribution, injected}, events, outcome),
    do: Lagrange.ModelAccess.Consumption.record_delegated(attribution, events, outcome, injected)
end
