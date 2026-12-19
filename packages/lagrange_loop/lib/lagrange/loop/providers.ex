defmodule Lagrange.Loop.Providers do
  @moduledoc """
  The capacity providers of a host profile (`coding-loop/FR-184`, design D1
  of `schedule-coder-turns-across-credentials`): each one credential, with a
  kind (`Lagrange.Loop.Agent.Kind`), lanes and a grant naming the tenants it
  serves. With no `providers` key the loop serves from one provider
  `default` of kind `claude_cli` running as the loop's own account.

  `check/2` refuses a provider whose kind has no adapter in this loop, whose
  declaration leaves an item of the adapter contract unmet, whose kind keeps
  none of the product's deny hooks, whose CLI version no recorded fixture
  covers, or whose Unix account the loop may not run the turn as
  (`sudo -n -l`). Each refusal names the provider, the kind and the item.
  No row ever holds a credential's value: an `api` provider's `key_env` is
  shown by name and whether it is set.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Agent.{Cli, Kind}

  @keys [
    :name,
    :kind,
    :account,
    :config_dir,
    :key_env,
    :lanes,
    :lanes_max,
    :plan,
    :weekly_tokens,
    :weekly_turns,
    :reserve,
    :grant,
    :models
  ]
  @kinds [:claude_cli, :codex_cli, :cursor_cli, :api]
  @adapters %{claude_cli: Cli}
  @claude_named [:claude_cli, :api]
  @lagrange_as "/usr/local/bin/lagrange-as"
  @checked {__MODULE__, :host_checked}

  @type t :: %{
          name: String.t(),
          kind: Kind.name(),
          account: String.t() | nil,
          config_dir: Path.t() | nil,
          key_env: String.t() | nil,
          lanes: pos_integer(),
          lanes_max: pos_integer(),
          plan: atom() | nil,
          weekly_tokens: pos_integer() | nil,
          weekly_turns: pos_integer() | nil,
          reserve: number() | nil,
          grant: [String.t()],
          models: keyword(),
          default: boolean()
        }

  @type state :: :ok | :not_granted | {:refused, String.t()}

  @doc "The keys a provider entry may hold (design D10)."
  @spec keys() :: [atom()]
  def keys, do: @keys

  @doc "The provider kinds (design D10)."
  @spec kinds() :: [Kind.name()]
  def kinds, do: @kinds

  @doc """
  The providers of a profile's `providers` value, every default filled in,
  or `{:error, entry}` naming the first entry that does not read.
  """
  @spec parse(term()) :: {:ok, [t()]} | {:error, String.t()}
  def parse([_ | _] = entries) do
    entries
    |> Enum.reduce_while({:ok, []}, fn entry, {:ok, acc} ->
      case entry(entry) do
        {:ok, p} ->
          if Enum.any?(acc, &(&1.name == p.name)),
            do: {:halt, {:error, "`#{p.name}` (named twice)"}},
            else: {:cont, {:ok, [p | acc]}}

        :error ->
          {:halt, {:error, label(entry)}}
      end
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end
  end

  def parse(other), do: {:error, inspect(other)}

  defp entry(entry) do
    with true <- Keyword.keyword?(entry),
         [] <- Keyword.keys(entry) -- @keys,
         name when is_binary(name) and name != "" <- entry[:name],
         kind when kind in @kinds <- entry[:kind],
         lanes when is_integer(lanes) and lanes > 0 <- Keyword.get(entry, :lanes, 1),
         max when is_integer(max) and max >= lanes <- Keyword.get(entry, :lanes_max, lanes),
         [_ | _] = grant <- entry[:grant],
         true <- Enum.all?(grant, &(is_binary(&1) and &1 != "")),
         models when is_list(models) <- Keyword.get(entry, :models, []),
         true <- Keyword.keyword?(models),
         true <- optional(entry) do
      {:ok,
       %{
         name: name,
         kind: kind,
         account: entry[:account],
         config_dir: entry[:config_dir],
         key_env: entry[:key_env],
         lanes: lanes,
         lanes_max: max,
         plan: entry[:plan],
         weekly_tokens: entry[:weekly_tokens],
         weekly_turns: entry[:weekly_turns],
         reserve: entry[:reserve],
         grant: grant,
         models: models,
         default: false
       }}
    else
      _ -> :error
    end
  end

  defp optional(entry) do
    Enum.all?(entry, fn
      {:account, v} -> is_binary(v) and Regex.match?(~r/\A[a-z_][a-z0-9_-]{0,31}\z/, v)
      {:config_dir, v} -> is_binary(v) and Path.type(v) == :absolute
      {:key_env, v} -> is_binary(v) and Regex.match?(~r/\A[A-Z_][A-Z0-9_]*\z/, v)
      {:plan, v} -> is_atom(v) and not is_nil(v)
      {key, v} when key in [:weekly_tokens, :weekly_turns] -> is_integer(v) and v > 0
      {:reserve, v} -> is_number(v) and v >= 0 and v < 1
      _ -> true
    end)
  end

  defp label(entry) do
    if Keyword.keyword?(entry) and is_binary(entry[:name]),
      do: "`#{entry[:name]}`",
      else: inspect(entry)
  end

  @doc """
  The providers a loop serves from: the profile's, or the one `default`
  provider of kind `claude_cli`, the loop's own account, with the profile's
  or the loop's `lanes`, granted to the loop's tenant.
  """
  @spec all(map() | nil, keyword()) :: [t()]
  def all(profile, config \\ [])

  def all(%{providers: [_ | _] = providers}, _config), do: providers

  def all(profile, config) do
    lanes = (profile && Map.get(profile, :lanes)) || config[:lanes] || 1

    [
      %{
        name: "default",
        kind: :claude_cli,
        account: nil,
        config_dir: config[:config_dir],
        key_env: nil,
        lanes: lanes,
        lanes_max: lanes,
        plan: profile && Map.get(profile, :plan),
        weekly_tokens: profile && Map.get(profile, :weekly_tokens),
        weekly_turns: nil,
        reserve: profile && Map.get(profile, :reserve),
        grant: [tenant(profile)],
        models: [],
        default: true
      }
    ]
  end

  @doc """
  The loop's tenant: the profile's `tenant`, else the product checkout's
  directory name.
  """
  @spec tenant(map() | nil) :: String.t()
  def tenant(%{tenant: tenant}) when is_binary(tenant), do: tenant
  def tenant(%{checkout: checkout}) when is_binary(checkout), do: Path.basename(checkout)
  def tenant(_profile), do: Path.basename(File.cwd!())

  @doc "Whether `provider` maps the loop's `model` name to one of its kind's (design D1)."
  @spec maps?(t(), String.t() | atom() | nil) :: boolean()
  def maps?(_provider, nil), do: true
  def maps?(%{kind: kind}, _model) when kind in @claude_named, do: true

  def maps?(%{models: models}, model),
    do: Enum.any?(Keyword.keys(models), &(Atom.to_string(&1) == to_string(model)))

  @doc """
  Each provider with its state for the loop of `tenant`: `:ok`,
  `:not_granted`, or `{:refused, reason}` naming the kind and the item.

  Options: `:tenant`, `:adapters` (kind to module, for a test), `:settings`
  (the product's project settings file, for the guards item), `:version`
  (`fn provider -> version | nil end`), `:sudo` (`fn account -> boolean end`),
  and `:host`, false to skip the version and sudo checks. The `default`
  provider is today's loop and takes neither host check.
  """
  @spec check([t()], keyword()) :: [{t(), state()}]
  def check(providers, opts \\ []) do
    tenant = Keyword.fetch!(opts, :tenant)
    adapters = Keyword.get(opts, :adapters, @adapters)

    for p <- providers do
      state =
        cond do
          tenant not in p.grant -> :not_granted
          true -> adapter_state(p, Map.get(adapters, p.kind), opts)
        end

      {p, state}
    end
  end

  defp adapter_state(p, nil, _opts),
    do: {:refused, "kind #{p.kind} has no adapter in this loop (item turn)"}

  defp adapter_state(p, adapter, opts) do
    with :ok <- contract(p, adapter),
         :ok <- guards(p, adapter, opts[:settings]),
         :ok <- host(p, adapter, opts) do
      :ok
    end
  end

  defp contract(p, adapter) do
    case Kind.check(adapter) do
      :ok ->
        :ok

      {:error, items} ->
        {:refused, "kind #{p.kind} declares no mechanism for #{Enum.join(items, ", ")}"}
    end
  end

  defp guards(_p, _adapter, nil), do: :ok

  defp guards(p, adapter, settings) do
    case Kind.refusal(adapter, settings) do
      :ok -> :ok
      {:error, hook} -> {:refused, "kind #{p.kind} keeps no guard (item guards): #{hook}"}
    end
  end

  defp host(%{default: true}, _adapter, _opts), do: :ok

  defp host(p, adapter, opts) do
    if Keyword.get(opts, :host, true) do
      version = Keyword.get(opts, :version, &version/1).(p)
      sudo = Keyword.get(opts, :sudo, &sudo?/1)

      cond do
        not covered?(adapter, version) ->
          {:refused,
           "kind #{p.kind} has no recorded fixture for CLI version #{version || "unknown"} " <>
             "(covered: #{Enum.join(Kind.versions(adapter), ", ")})"}

        p.account != nil and not sudo.(p.account) ->
          {:refused, "the loop may not run turns as #{p.account} (sudo -n -l #{@lagrange_as})"}

        true ->
          :ok
      end
    else
      :ok
    end
  end

  # A CLI version is covered when a recorded fixture names its major and
  # minor version: fixtures pin the stream format, which a patch release keeps.
  defp covered?(_adapter, nil), do: false

  defp covered?(adapter, version) do
    minor = &(&1 |> String.split(".") |> Enum.take(2))
    Enum.any?(Kind.versions(adapter), &(minor.(&1) == minor.(version)))
  end

  defp version(%{kind: :claude_cli} = p) do
    argv = if p.account, do: ["-n", @lagrange_as, p.account, "claude", "--version"], else: nil

    {cmd, args} =
      if argv, do: {"sudo", argv}, else: {"claude", ["--version"]}

    case Lagrange.Loop.Spawn.cmd(cmd, args, stderr_to_stdout: true, deadline: 15_000) do
      {out, 0} ->
        case Regex.run(~r/\d+\.\d+\.\d+/, out),
          do: (
            [v] -> v
            _ -> nil
          )

      _ ->
        nil
    end
  rescue
    _ -> nil
  end

  defp version(_p), do: nil

  defp sudo?(account) do
    match?(
      {_, 0},
      Lagrange.Loop.Spawn.cmd("sudo", ["-n", "-l", @lagrange_as, account],
        stderr_to_stdout: true,
        deadline: 15_000
      )
    )
  rescue
    _ -> false
  end

  @doc """
  Runs `check/2` with the host checks and keeps its answer for this node, so
  the per-turn pool (`serving/2`) reads it without starting a process.
  Answers the checked rows.
  """
  @spec configure([t()], keyword()) :: [{t(), state()}]
  def configure(providers, opts) do
    checked = check(providers, opts)
    kept = :persistent_term.get(@checked, %{})

    :persistent_term.put(
      @checked,
      Map.merge(kept, Map.new(checked, fn {p, s} -> {p.name, s} end))
    )

    checked
  end

  @doc """
  The providers that serve the loop of `tenant` now: granted, with an
  adapter meeting the contract, and not refused by the last `configure/2`.
  """
  @spec serving([t()], keyword()) :: [t()]
  def serving(providers, opts) do
    kept = :persistent_term.get(@checked, %{})

    for {p, :ok} <- check(providers, Keyword.put(opts, :host, false)),
        Map.get(kept, p.name, :ok) == :ok,
        do: p
  end

  @doc """
  The start refusals of `coding-loop/FR-184`: none while one provider
  serves, else one reason per provider naming its state.
  """
  @spec refusals([{t(), state()}]) :: [String.t()]
  def refusals(checked) do
    if Enum.any?(checked, &(elem(&1, 1) == :ok)),
      do: [],
      else: for({p, s} <- checked, do: "provider #{p.name}: #{shown(s)}")
  end

  @doc "One provider's row for `providers` and `status --json`, with no credential value."
  @spec row(t(), state(), map()) :: map()
  def row(p, state, env \\ Lagrange.Env.all()) do
    %{
      "name" => p.name,
      "kind" => Atom.to_string(p.kind),
      "account" => p.account || "the loop's account",
      "lanes" => p.lanes,
      "lanes_max" => p.lanes_max,
      "grant" => p.grant,
      "state" => shown(state)
    }
    |> then(fn row ->
      if p.key_env,
        do:
          Map.put(row, "key_env", %{"name" => p.key_env, "set" => env[p.key_env] not in [nil, ""]}),
        else: row
    end)
  end

  @doc "A provider's state as text."
  @spec shown(state()) :: String.t()
  def shown(:ok), do: "free"
  def shown(:not_granted), do: "not granted"
  def shown({:refused, reason}), do: "refused: " <> reason
end
