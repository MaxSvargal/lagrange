defmodule Lagrange.Loop.HostProfile do
  @moduledoc """
  The host profile (`coding-loop/FR-140`): the only values that may differ
  between two hosts running one product's loop, read from the file
  `LAGRANGE_LOOP_HOST` names, else `$XDG_CONFIG_HOME/lagrange/loop_host.exs`.
  A missing file gives every default; a key of the `loop:` settings refuses,
  and an unknown key is ignored with a warning (`coding-loop/FR-2038`).
  A `docker_host` is the account's container engine socket, given to every
  process the loop starts as `DOCKER_HOST` (`export/1`). `accounts` is the pool of agent
  CLI accounts every loop reading the profile spreads its turns over
  (`coding-loop/FR-240`). `run_memory` is the bytes one run may take, which
  with the cores sets the default turn limit (`coding-loop/FR-321`, default
  2 GB). A `verify_host` is the ssh destination the run's gates run on
  (`Lagrange.Loop.Gate`); without one they run here.
  `slots` is the size of the pool of warm slots a loop takes its checkout
  from (`coding-loop/FR-447`); without it the pool has as many slots as the
  profile's `lanes`, and 0 keeps the cold worktree of each loop.
  `answers` is how many recorded answers a watch delivers at once (`coding-loop/FR-733`, default 4).
  `load_per_core` replaces the `loop:` load per core of the gate's route floor
  on that host (`coding-loop/FR-523`); no turn waits on it (`coding-loop/FR-1917`).
  `steward` holds `every_minutes: N`, the steward's timer on the account whose
  loop database it writes (`deployment/FR-441`), and `checkouts: DIR`, the
  directory of the steward's checkouts (`coding-loop/FR-622`).
  `route_floor` is the load per core over which a routed gate sends its tree
  to the seat and compiles nothing here (`coding-loop/FR-764`, default
  `load_per_core`; 0 keeps the route through `mix gatehouse.remote`).
  `route_wait` is how many seconds a gate a remote seat refused waits for
  that seat while this host is the busier per core (`coding-loop/FR-1503`,
  default 900; 0 runs it here at once).
  `order` lists the loop database's repositories by checkout base name, first
  served first: a repository's watch starts no code loop while one listed
  before it waits for a slot (`coding-loop/FR-1918`).
  `effect_commands` names the read-only commands a change's `effect:` may
  read as `command:NAME`, name to argv (`coding-loop/FR-1625`).
  `ignore_units` lists the failed units the watch does not raise as items
  (`coding-loop/FR-1620`). `lanes_min` is the floor of running loops while the
  load is over the bound, default `lanes` (`coding-loop/FR-561`).
  `agent_seats` is the absolute directory of the host's agent session
  scheduler (`Lagrange.Loop.AgentSeat`, `coding-loop/FR-1954`); without it no
  turn takes a seat.
  `providers` declares the host's capacity providers and `tenant` names the
  loop's tenant their grants name (`coding-loop/FR-184`, `Lagrange.Loop.Providers`).
  `lane_reports` is the directory of the host's lane briefs and reports, whose
  done lanes the steward lands (`Lagrange.Loop.Steward.HandbackLand`); without it none.
  `lane_launch: [PROGRAM, ARG, ...]` starts a lane that has no `NAME.launch` there,
  run with no shell, the lane's name added last (`coding-loop/FR-12475`).
  `lane_queue` is the file of the lanes to launch next, one name first on each line
  and the changes of the lane in a word `changes=ID,ID` (`Lagrange.Loop.LaneQueue`),
  and `mirrors` lists the host's bare repositories: `checkin` reads both
  (`coding-loop/FR-12412`).
  `push: true` pushes each landing to the host's mirror where the repository's
  `loop:` settings name no `push:` (`coding-loop/FR-1545`, `Lagrange.Loop.Config.load/1`).
  `task_gate: :end` checks each task of the host's loops by its own tests and leaves the
  full gate to the finish, where the repository keeps the default `task_gate: :async`
  (`coding-loop/FR-12494`).
  """
  @moduledoc tier: :internal

  require Logger

  @keys [
    :name,
    :root,
    :database,
    :service,
    :docker_host,
    :verify_host,
    :lanes,
    :lanes_min,
    :plan,
    :weekly_tokens,
    :reserve,
    :accounts,
    :run_memory,
    :answers,
    :slots,
    :load_per_core,
    :steward,
    :route_floor,
    :route_wait,
    :order,
    :effect_commands,
    :ignore_units,
    :agent_seats,
    :providers,
    :tenant,
    :lane_reports,
    :lane_launch,
    :lane_queue,
    :mirrors,
    :push,
    :task_gate
  ]
  @budgets [:lanes, :plan, :weekly_tokens, :reserve, :load_per_core]
  @services [:launchd, :systemd, :none]
  @run_memory 2 * 1024 * 1024 * 1024
  @cgroup "/sys/fs/cgroup"
  @answers 4

  defstruct [:file, :path, :checkout, given: %{}, ignored: []] ++ @keys

  @type t :: %__MODULE__{}

  @doc "The path the profile is read from under `env`."
  @spec path(map()) :: Path.t()
  def path(env \\ os_env()) do
    case env["LAGRANGE_LOOP_HOST"] do
      path when is_binary(path) and path != "" ->
        Path.expand(path)

      _ ->
        config =
          env["XDG_CONFIG_HOME"] || Path.join(env["HOME"] || System.user_home!(), ".config")

        Path.join([config, "lagrange", "loop_host.exs"])
    end
  end

  @doc """
  The profile of the checkout at `checkout` under `env`, every default
  filled in, or `{:error, reason}` naming the file and what it may not hold.
  """
  @spec load(Path.t(), map()) :: {:ok, t()} | {:error, String.t()}
  def load(checkout, env \\ os_env()) do
    path = path(env)

    with {:ok, terms} <- read(path) do
      build(Path.expand(checkout), path, terms, env)
    end
  end

  @doc "As `load/2`, raising `Mix.Error` with the reason."
  @spec load!(Path.t(), map()) :: t()
  def load!(checkout, env \\ os_env()) do
    case load(checkout, env) do
      {:ok, profile} -> profile
      {:error, reason} -> Mix.raise("the loop refused to start: " <> reason)
    end
  end

  @doc """
  The `accounts` of `profile` as its file holds them now, so a run started
  before the file changed takes its turns on the rows it names now
  (`coding-loop/FR-1895`); the loaded rows when the profile has no file or
  the file no longer reads.
  """
  @spec current_accounts(t()) :: [map()]
  def current_accounts(%__MODULE__{file: nil} = profile), do: profile.accounts

  def current_accounts(%__MODULE__{file: file} = profile) do
    with {:ok, terms} when is_list(terms) <- read(file),
         {:ok, accounts} <- value(:accounts, Keyword.get(terms, :accounts, [])) do
      accounts
    else
      _ -> profile.accounts
    end
  end

  @doc "Whether the profile file under `env` holds `push: true` (`coding-loop/FR-1545`)."
  @spec push?(map()) :: boolean()
  def push?(env \\ os_env()), do: setting(env, :push) == true

  @doc "Whether the profile file under `env` holds `task_gate: :end` (`coding-loop/FR-12494`)."
  @spec own_tests?(map()) :: boolean()
  def own_tests?(env \\ os_env()), do: setting(env, :task_gate) == :end

  defp setting(env, key) do
    case read(path(env)) do
      {:ok, terms} when is_list(terms) -> terms[key]
      _ -> nil
    end
  end

  @doc """
  The machine budgets of `config` with the profile's values over the
  `loop:` ones: per key `%{value:, source:, loop:}`, source `"profile"`
  or `"loop"`.
  """
  @spec budgets(t(), keyword()) :: %{atom() => map()}
  def budgets(%__MODULE__{} = profile, config) do
    Map.new(@budgets, fn key ->
      loop = loop_value(config, key)

      case Map.fetch(profile.given, key) do
        {:ok, value} -> {key, %{value: value, source: "profile", loop: loop}}
        :error -> {key, %{value: loop, source: "loop", loop: loop}}
      end
    end)
  end

  @doc """
  `config` as this host runs it: each machine budget the profile holds
  put over the `loop:` value, every other key untouched.
  """
  @spec on_host(t(), keyword()) :: keyword()
  def on_host(%__MODULE__{} = profile, config) do
    Enum.reduce(budgets(profile, config), config, fn
      {_key, %{source: "loop"}}, config ->
        config

      {key, %{value: value}}, config when key in [:weekly_tokens, :reserve] ->
        Keyword.update(config, :budget, [{key, value}], &Keyword.put(&1, key, value))

      {key, %{value: value}}, config ->
        Keyword.put(config, key, value)
    end)
  end

  @doc """
  Puts the profile's `docker_host` into the OS environment as `DOCKER_HOST`, so every
  process the loop starts inherits it; a profile without one leaves the environment alone.
  """
  @spec export(t()) :: :ok
  def export(%__MODULE__{docker_host: nil}), do: :ok
  def export(%__MODULE__{docker_host: host}), do: System.put_env("DOCKER_HOST", host)

  @doc "Puts `DOCKER_HOST` back to `previous`, the value read before `export/1`; nil unsets it."
  @spec restore(String.t() | nil) :: :ok
  def restore(nil), do: System.delete_env("DOCKER_HOST")
  def restore(previous), do: System.put_env("DOCKER_HOST", previous)

  @doc "Where the profile's machine keeps one file per running turn (`coding-loop/FR-012`)."
  @spec turns_dir(t()) :: Path.t()
  def turns_dir(%__MODULE__{root: root}), do: Path.join(root, "turns")

  @doc "The host's agent session seat store, or `nil` when the profile names none (`coding-loop/FR-1954`)."
  @spec seats_dir(t() | nil) :: Path.t() | nil
  def seats_dir(%__MODULE__{agent_seats: dir}), do: dir
  def seats_dir(_profile), do: nil

  @doc """
  The machine's one-minute load, its cores, whether a proof runs and the
  share of CPU time stolen by the hypervisor (`coding-loop/FR-523`,
  `coding-loop/FR-673`): on Linux `/proc/loadavg`, an
  active `prepush.slice` unit of any account (`proof_unit?/1`, else this
  account's `lagrange-prepush-*` user unit) and `steal/2` of `/proc/stat` since
  this process's previous reading, elsewhere `sysctl -n vm.loadavg`, a live
  heavy-run record and steal 0. A load that does not read is 0. `aged` is
  the aged heavy run of `aged/1` (`coding-loop/FR-605`), or nil.
  """
  @spec reading() :: %{
          load: float(),
          cores: pos_integer(),
          proof: boolean(),
          steal: float(),
          aged: map() | nil
        }
  def reading do
    linux? = :os.type() == {:unix, :linux}

    %{
      load: one_minute(linux?),
      # The machine's own, not this VM's: a loop started with `+S 8` held a load
      # of 55 on 64 cores against 8 and kept each check waiting for its limit.
      cores: Gatehouse.HeavyRun.Seat.load_cpus(),
      proof: proof?(linux?),
      steal: stolen(linux?),
      aged: aged()
    }
  end

  @doc """
  The heavy run this account's queues publish as aged under `state_dir`
  (`testing/FR-1408`), `%{"id" => id, "waited" => seconds}` with more, or
  nil; a publication not refreshed for over 60 s is not one
  (`coding-loop/FR-605/S3`).
  """
  @spec aged(Path.t()) :: map() | nil
  def aged(state_dir \\ Gatehouse.HeavyRun.Records.state_dir()),
    do: Gatehouse.HeavyRun.Queue.aged(state_dir)

  @doc """
  Whether a `prepush.slice` unit of any account runs under the cgroup tree
  at `root` (`coding-loop/FR-673`): a user manager's slice directory there
  names each of its active units, and every account may read it.
  """
  @spec proof_unit?(Path.t()) :: boolean()
  def proof_unit?(root),
    do:
      [root, "user.slice/user-*.slice/user@*.service/prepush.slice/*.service"]
      |> Path.join()
      |> Path.wildcard() != []

  @doc """
  The share of CPU time in the steal column of the `cpu` line of `/proc/stat`
  between the texts `before` and `later`; with no `before`, since boot. A
  line with no steal column, or no time between the two, gives 0.
  """
  @spec steal(String.t() | nil, String.t() | nil) :: float()
  def steal(before, later) do
    with [_, _, _, _, _, _, _, s1 | _] = t1 <- cpu_times(later),
         [_, _, _, _, _, _, _, s0 | _] = t0 <- cpu_times(before) || List.duplicate(0, 8),
         total when total > 0 <- total(t1) - total(t0) do
      (s1 - s0) / total
    else
      _ -> 0.0
    end
  end

  # user, nice, system, idle, iowait, irq, softirq and steal; guest time is in user already.
  defp total(times), do: times |> Enum.take(8) |> Enum.sum()

  defp cpu_times(nil), do: nil

  defp cpu_times(text) do
    case Regex.run(~r/^cpu\s+(.*)$/m, text) do
      [_, fields] -> fields |> String.split() |> Enum.map(&String.to_integer/1)
      _ -> nil
    end
  end

  @stat_key {__MODULE__, :stat}

  defp stolen(false), do: 0.0

  defp stolen(true) do
    case File.read("/proc/stat") do
      {:ok, text} ->
        before = Process.put(@stat_key, text)
        steal(before, text)

      _ ->
        0.0
    end
  end

  defp one_minute(true) do
    case File.read("/proc/loadavg") do
      {:ok, text} -> first_number(text)
      _ -> 0.0
    end
  end

  defp one_minute(false) do
    case Lagrange.Loop.Spawn.cmd("sysctl", ~w(-n vm.loadavg),
           stderr_to_stdout: true,
           deadline: 10_000
         ) do
      {text, 0} -> first_number(String.trim_leading(text, "{"))
      _ -> 0.0
    end
  rescue
    ErlangError -> 0.0
  end

  defp first_number(text) do
    case text |> String.split() |> List.first("") |> Float.parse() do
      {x, _} -> x
      :error -> 0.0
    end
  end

  defp proof?(true) do
    if File.dir?(Path.join(@cgroup, "user.slice")),
      do: proof_unit?(@cgroup),
      else: own_proof_unit?()
  end

  defp proof?(false) do
    case Gatehouse.HeavyRun.Records.read(Gatehouse.HeavyRun.port()) do
      %{"pid" => pid} -> Lagrange.Loop.TurnSlots.os_alive?(to_string(pid))
      _ -> false
    end
  end

  defp own_proof_unit? do
    args =
      ~w(--user list-units --plain --no-legend --state=active,activating lagrange-prepush-*)

    case System.find_executable("systemctl") do
      nil ->
        false

      exe ->
        match?(
          {out, 0} when byte_size(out) > 0,
          Lagrange.Loop.Spawn.cmd(exe, args, stderr_to_stdout: true, deadline: 60_000)
        )
    end
  end

  @doc "Where the loop keeps a gate run's whole output (`coding-loop/FR-263`)."
  @spec gates_dir(t()) :: Path.t()
  def gates_dir(%__MODULE__{root: root}), do: Path.join(root, "gates")

  @doc "Where the loop puts a run's worktree for the checkout of `profile`."
  @spec worktrees_dir(t()) :: Path.t()
  def worktrees_dir(%__MODULE__{root: root, checkout: checkout}),
    do: Path.join([root, "worktrees", Path.basename(checkout)])

  @doc """
  The warm-slot pool of the checkout of `profile` (`coding-loop/FR-447`):
  `%{dir:, size:, warm:}`, the slots under `root/slots/<checkout>-<hash>` and
  the seeds under `root/warm`, or nil for no profile or a pool of 0. A slot
  is a worktree of one repository, so the hash of the checkout's absolute
  path keeps two checkouts of the same name on one host apart.
  """
  @spec pool(t() | nil) :: %{dir: Path.t(), size: pos_integer(), warm: Path.t()} | nil
  def pool(nil), do: nil

  def pool(%__MODULE__{root: root, checkout: checkout} = profile) do
    case pool_size(profile) do
      0 ->
        nil

      size ->
        %{
          dir: Path.join([root, "slots", pool_name(checkout)]),
          size: size,
          warm: warm_dir(profile)
        }
    end
  end

  @doc "The slots `pool/1` gives `profile`, 0 for no pool."
  @spec pool_size(t()) :: non_neg_integer()
  def pool_size(%__MODULE__{slots: slots, lanes: lanes}), do: slots || lanes || 0

  @doc """
  The pool of `profile` with `slots` and `lanes` as its file holds them now
  (`coding-loop/FR-589`), or `{:error, reason}` naming the file when it no
  longer reads or gives no pool.
  """
  @spec current_pool(t()) :: map() | {:error, String.t()}
  def current_pool(%__MODULE__{file: nil} = profile),
    do: pool(profile) || {:error, "the host profile gives no pool"}

  def current_pool(%__MODULE__{file: file} = profile) do
    with {:ok, terms} when is_list(terms) <- read(file),
         {:ok, terms, _ignored} <- closed(terms, file),
         {:ok, given} <- values(terms, file),
         %{} = pool <- pool(%{profile | slots: given[:slots], lanes: given[:lanes]}) do
      pool
    else
      {:ok, :none} -> {:error, "the host profile #{file} is gone"}
      {:error, _} = error -> error
      nil -> {:error, "the host profile #{file} gives no pool"}
    end
  end

  defp pool_name(checkout) do
    path = Path.expand(checkout)
    hash = :crypto.hash(:sha256, path) |> Base.encode16(case: :lower) |> binary_part(0, 8)
    Path.basename(path) <> "-" <> hash
  end

  @doc "Where the loop keeps the warm seed of each lock key (`coding-loop/FR-446`)."
  @spec warm_dir(t()) :: Path.t()
  def warm_dir(%__MODULE__{root: root}), do: Path.join(root, "warm")

  @doc "How many answers a watch under `profile` delivers at once (`coding-loop/FR-733`)."
  @spec answers(t() | nil) :: pos_integer()
  def answers(nil), do: @answers
  def answers(%__MODULE__{answers: answers}), do: answers

  @doc """
  The line `status` prints when the `slots` of `profile` differ from the
  inventory row's the loop_host role recorded in the file as `# inventory
  slots: N` (`coding-loop/FR-10194`), naming both; else nil.
  """
  @spec slots_drift(t() | nil) :: String.t() | nil
  def slots_drift(%__MODULE__{file: file, slots: slots}) when is_binary(file) do
    with {:ok, text} <- File.read(file),
         [_, row] <- Regex.run(~r/^# inventory slots: (\d+)$/m, text),
         true <- row != to_string(slots) do
      "Slots: #{inspect(slots)} in the host profile #{file}, #{row} in its inventory row; " <>
        "converge the host to apply the row\n\n"
    else
      _ -> nil
    end
  end

  def slots_drift(_profile), do: nil

  @doc "The profile block `status` prints: its file, values and budgets."
  @spec block(t(), keyword()) :: map()
  def block(%__MODULE__{} = profile, config) do
    %{
      "file" => profile.file,
      "path" => profile.path,
      "name" => profile.name,
      "root" => profile.root,
      "database" => redact(profile.database),
      "service" => Atom.to_string(profile.service),
      "verify_host" => profile.verify_host,
      "accounts" => Enum.map(profile.accounts, & &1.name),
      "providers" =>
        for(
          p <- Lagrange.Loop.Providers.all(profile, config),
          do: Lagrange.Loop.Providers.row(p, :ok)
        ),
      "supplied" => profile.given |> Map.keys() |> Enum.map(&Atom.to_string/1) |> Enum.sort(),
      "ignored" => Enum.map(profile.ignored, &Atom.to_string/1),
      "budgets" =>
        Map.new(budgets(profile, config), fn {key, b} ->
          {Atom.to_string(key),
           %{"value" => json(b.value), "source" => b.source, "loop" => json(b.loop)}}
        end)
    }
  end

  @doc "The profile block as `status` lines."
  @spec lines(t(), keyword()) :: [String.t()]
  def lines(%__MODULE__{} = profile, config) do
    head =
      if profile.file,
        do: "Host profile: #{profile.file}",
        else: "Host profile: none (no file at #{profile.path}), every default"

    values =
      for key <- [:name, :root, :database, :service, :docker_host, :verify_host],
          key not in [:docker_host, :verify_host] or Map.has_key?(profile.given, key) do
        source = if Map.has_key?(profile.given, key), do: "profile", else: "default"
        value = if key == :database, do: redact(profile.database), else: Map.fetch!(profile, key)
        "  #{key}: #{value} (#{source})"
      end

    budgets =
      for key <- @budgets do
        b = budgets(profile, config)[key]

        case b.source do
          "profile" -> "  #{key}: #{shown(b.value)} (profile; loop: #{shown(b.loop)})"
          "loop" -> "  #{key}: #{shown(b.value)} (loop:)"
        end
      end

    accounts =
      if profile.accounts == [],
        do: [],
        else: ["  accounts: #{Enum.map_join(profile.accounts, ", ", & &1.name)} (profile)"]

    ignored =
      if profile.ignored == [],
        do: [],
        else: [
          "  ignored: #{Enum.map_join(profile.ignored, ", ", &"`#{&1}`")} (unknown to this loop)"
        ]

    [head | values ++ accounts ++ budgets ++ ignored]
  end

  defp shown(nil), do: "none"
  defp shown(value), do: to_string(value)

  defp json(value) when is_atom(value) and not is_nil(value) and not is_boolean(value),
    do: Atom.to_string(value)

  defp json(value), do: value

  defp loop_value(config, key) when key in [:weekly_tokens, :reserve],
    do: get_in(config, [:budget, key])

  defp loop_value(config, key), do: config[key]

  defp read(path) do
    if File.regular?(path) do
      try do
        case Code.eval_file(path) do
          {terms, _} when is_list(terms) ->
            if Keyword.keyword?(terms),
              do: {:ok, terms},
              else: {:error, "the host profile #{path} is not a keyword list"}

          {other, _} ->
            {:error, "the host profile #{path} is not a keyword list: #{inspect(other)}"}
        end
      rescue
        e -> {:error, "the host profile #{path} does not read: #{Exception.message(e)}"}
      end
    else
      {:ok, :none}
    end
  end

  defp build(checkout, path, terms, env) do
    file = if terms == :none, do: nil, else: path
    terms = if terms == :none, do: [], else: terms

    with {:ok, terms, ignored} <- closed(terms, path),
         {:ok, supplied} <- values(terms, path) do
      for key <- ignored do
        Logger.warning(
          "the host profile #{path} holds `#{key}`, which this loop does not know; " <>
            "the key is ignored"
        )
      end

      defaults = %{
        name: hostname(),
        root: Path.join(Path.dirname(checkout), "_loop"),
        service: :none,
        docker_host: nil,
        verify_host: nil,
        lanes: nil,
        lanes_min: nil,
        plan: nil,
        weekly_tokens: nil,
        reserve: nil,
        accounts: [],
        run_memory: @run_memory,
        answers: @answers,
        slots: nil,
        load_per_core: nil,
        steward: nil,
        route_floor: nil,
        route_wait: nil,
        order: [],
        effect_commands: [],
        ignore_units: [],
        providers: [],
        tenant: nil,
        lane_reports: nil,
        lane_launch: nil,
        lane_queue: nil,
        mirrors: [],
        push: nil,
        task_gate: nil
      }

      {_source, database} = Lagrange.Loop.Database.resolve(supplied[:database], env)
      fields = defaults |> Map.merge(supplied) |> Map.put(:database, database)

      {:ok,
       struct!(
         __MODULE__,
         Map.merge(fields, %{
           file: file,
           path: path,
           checkout: checkout,
           given: supplied,
           ignored: ignored
         })
       )}
    end
  end

  defp closed(terms, path) do
    unknown = Enum.uniq(Keyword.keys(terms) -- @keys)

    case Enum.filter(unknown, &(&1 in Lagrange.Loop.Config.keys())) do
      [] ->
        {:ok, Keyword.drop(terms, unknown), unknown}

      [key | _] ->
        {:error,
         "the host profile #{path} holds `#{key}`, which a host may not set; " <>
           "a host profile holds only #{Enum.map_join(@keys, ", ", &"`#{&1}`")}, " <>
           "and behaviour stays in the product's `loop:` settings"}
    end
  end

  defp values(terms, path) do
    Enum.reduce_while(terms, {:ok, %{}}, fn {key, value}, {:ok, acc} ->
      case value(key, value) do
        {:ok, v} ->
          {:cont, {:ok, Map.put(acc, key, v)}}

        {:error, {:providers, entry}} ->
          {:halt,
           {:error,
            "the host profile #{path} holds the `providers` entry #{entry}, expected " <>
              "[name:, kind:, grant: [tenant, ...]] with kind one of " <>
              "#{Enum.map_join(Lagrange.Loop.Providers.kinds(), ", ", &"`#{&1}`")}, " <>
              "optional keys #{Enum.map_join(Lagrange.Loop.Providers.keys(), ", ", &"`#{&1}`")}, " <>
              "lanes_max no less than lanes, and no two with the same name"}}

        {:error, entry} ->
          {:halt,
           {:error,
            "the host profile #{path} holds the `accounts` entry #{entry}, " <>
              "expected [name: \"...\"] with an optional absolute `dir` or Unix `user`, " <>
              "no two with the same name, dir or user and at most one with neither"}}

        :error ->
          {:halt,
           {:error,
            "the host profile #{path} sets `#{key}` to #{inspect(value)}, #{expected(key)}"}}
      end
    end)
  end

  defp value(:tenant, v) when is_binary(v) and v != "", do: {:ok, v}

  defp value(key, v)
       when key in [:name, :database, :docker_host, :verify_host] and is_binary(v) and v != "",
       do: {:ok, v}

  defp value(:root, v) when is_binary(v) and v != "", do: {:ok, Path.expand(v)}

  defp value(key, v) when key in [:lane_reports, :lane_queue] and is_binary(v) and v != "",
    do: {:ok, Path.expand(v)}

  defp value(:lane_launch, [_ | _] = v) do
    if Enum.all?(v, &(is_binary(&1) and &1 != "")), do: {:ok, v}, else: :error
  end

  defp value(:mirrors, v) when is_list(v) do
    if Enum.all?(v, &(is_binary(&1) and Path.type(&1) == :absolute)), do: {:ok, v}, else: :error
  end

  defp value(:agent_seats, v) when is_binary(v) and v != "" do
    if Path.type(v) == :absolute, do: {:ok, v}, else: :error
  end

  defp value(:service, v) when v in @services, do: {:ok, v}
  defp value(:push, v) when is_boolean(v), do: {:ok, v}
  defp value(:task_gate, v) when v in [:async, :end], do: {:ok, v}

  defp value(key, v)
       when key in [:lanes, :lanes_min, :weekly_tokens, :answers] and is_integer(v) and v > 0,
       do: {:ok, v}

  defp value(:plan, v) when is_atom(v) and not is_nil(v), do: {:ok, v}
  defp value(:run_memory, v) when is_integer(v) and v > 0, do: {:ok, v}
  defp value(:slots, v) when is_integer(v) and v >= 0, do: {:ok, v}
  defp value(:reserve, v) when is_number(v) and v >= 0 and v < 1, do: {:ok, v}
  defp value(:load_per_core, v) when is_number(v) and v > 0, do: {:ok, v}
  defp value(:route_floor, v) when is_number(v) and v >= 0, do: {:ok, v}
  defp value(:route_wait, v) when is_integer(v) and v >= 0, do: {:ok, v}
  defp value(:accounts, v) when is_list(v), do: accounts(v, [])

  defp value(:providers, v) do
    case Lagrange.Loop.Providers.parse(v) do
      {:ok, providers} -> {:ok, providers}
      {:error, entry} -> {:error, {:providers, entry}}
    end
  end

  defp value(:order, v) when is_list(v) do
    if Enum.all?(v, &(is_binary(&1) and &1 != "")) and Enum.uniq(v) == v,
      do: {:ok, v},
      else: :error
  end

  defp value(:ignore_units, v) when is_list(v) do
    if Enum.all?(v, &(is_binary(&1) and &1 != "")), do: {:ok, v}, else: :error
  end

  defp value(:effect_commands, v) when is_list(v) do
    if Keyword.keyword?(v) and Enum.all?(v, &argv?/1), do: {:ok, v}, else: :error
  end

  defp value(:steward, [_ | _] = v) do
    if Keyword.keyword?(v) and Enum.all?(v, &steward?/1), do: {:ok, v}, else: :error
  end

  defp value(_key, _v), do: :error

  defp steward?({:every_minutes, n}), do: is_integer(n) and n > 0
  defp steward?({:checkouts, dir}), do: is_binary(dir) and Path.type(dir) == :absolute
  defp steward?(_other), do: false

  defp argv?({_name, [_ | _] = argv}), do: Enum.all?(argv, &(is_binary(&1) and &1 != ""))
  defp argv?(_other), do: false

  defp accounts([], acc), do: {:ok, Enum.reverse(acc)}

  defp accounts([entry | rest], acc) do
    with true <- Keyword.keyword?(entry),
         [] <- Keyword.keys(entry) -- [:name, :dir, :user, :turns],
         name when is_binary(name) and name != "" <- entry[:name],
         {:ok, dir} <- account_dir(entry[:dir]),
         {:ok, user} <- account_user(entry[:user], dir),
         account = %{name: name, dir: dir, user: user},
         false <- Enum.any?(acc, &(&1.name == name or sign_in(&1) == sign_in(account))) do
      if Keyword.has_key?(entry, :turns),
        do:
          Logger.warning(
            "the host profile's `accounts` entry `#{name}` names `turns`, which no longer limits starts; " <>
              "the key is ignored, converge the host to drop it"
          )

      accounts(rest, [account | acc])
    else
      _ ->
        {:error,
         if(Keyword.keyword?(entry) and is_binary(entry[:name]),
           do: "`#{entry[:name]}`",
           else: inspect(entry)
         )}
    end
  end

  defp account_dir(nil), do: {:ok, nil}
  defp account_dir("/" <> _ = dir), do: {:ok, Path.expand(dir)}
  defp account_dir(_dir), do: :error

  defp account_user(nil, _dir), do: {:ok, nil}

  defp account_user(user, nil) when is_binary(user) do
    if Regex.match?(~r/\A[a-z_][a-z0-9_-]{0,31}\z/, user), do: {:ok, user}, else: :error
  end

  defp account_user(_user, _dir), do: :error

  defp sign_in(%{dir: nil, user: nil}), do: :default
  defp sign_in(%{dir: nil, user: user}), do: {:user, user}
  defp sign_in(%{dir: dir}), do: dir

  defp expected(:accounts), do: "expected a list of accounts"
  defp expected(:service), do: "expected one of #{inspect(@services)}"

  defp expected(key) when key in [:lanes, :lanes_min, :weekly_tokens, :answers],
    do: "expected a positive integer"

  defp expected(:plan), do: "expected an atom such as :max_5x"
  defp expected(:run_memory), do: "expected a positive number of bytes a run may take"
  defp expected(:slots), do: "expected a number of warm slots, 0 or more"
  defp expected(:reserve), do: "expected a share from 0 up to 1"
  defp expected(:load_per_core), do: "expected a positive load per core"

  defp expected(:steward),
    do:
      "expected [every_minutes: N] and [checkouts: DIR], one or both, N positive and DIR absolute"

  defp expected(:route_floor), do: "expected a load per core, 0 or more"
  defp expected(:route_wait), do: "expected a number of seconds, 0 or more"
  defp expected(:ignore_units), do: "expected a list of unit names"
  defp expected(:order), do: "expected a list of distinct repository names"
  defp expected(:agent_seats), do: "expected an absolute directory"
  defp expected(:mirrors), do: "expected a list of absolute directories"
  defp expected(:lane_launch), do: "expected a program and its arguments, a list of strings"
  defp expected(:push), do: "expected true or false"
  defp expected(:task_gate), do: "expected :async or :end"

  defp expected(:effect_commands),
    do: "expected [name: [\"executable\", \"arg\", ...]], each argv a non-empty list of strings"

  defp expected(_key), do: "expected a non-empty string"

  defp hostname do
    {:ok, name} = :inet.gethostname()
    to_string(name)
  end

  defp redact(url) do
    case URI.parse(url) do
      %URI{userinfo: info} = uri when is_binary(info) ->
        user = info |> String.split(":", parts: 2) |> hd()
        URI.to_string(%{uri | userinfo: user})

      _ ->
        url
    end
  end

  @doc """
  The OS environment the loop reads its profile, home and `PATH` from: the
  platform's reader, so under test the variables the test declared over the
  node's.
  """
  @spec os_env() :: %{String.t() => String.t()}
  def os_env, do: Lagrange.Env.all()
end
