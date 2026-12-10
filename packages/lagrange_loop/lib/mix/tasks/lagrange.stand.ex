defmodule Mix.Tasks.Lagrange.Stand do
  use Boundary, classify_to: Lagrange.Loop

  @shortdoc "Runs, scores and tunes the loop's stand scenarios"
  @moduledoc """
  The loop's simulation stand (`coding-loop/FR-2188`):

      mix lagrange.stand run [SCENARIO...] [--scratch DIR] [--live --budget USD [--model M]]
      mix lagrange.stand report [--scenario NAME] [--window 14d] [--compare KEY]
      mix lagrange.stand tune KEY=VALUE --guard METRIC<=LIMIT [--runs N]

  `run` plays the named scenarios of `Lagrange.Loop.Stand.Catalog`, or all
  of them, each in a fresh scratch directory under `--scratch` (default a
  temp folder) that is removed at its end. Prints one line per scenario:
  its name, `pass` or `fail`, ticks and spent tokens. Exits non-zero when
  one fails. The scenarios' records live in a sandbox of the loop's
  database and are rolled back. With `--live --budget USD` the coder is
  the real agent CLI, each call priced and the session halted at the call
  that crosses the budget (`coding-loop/FR-2190`).

  `report` scores the finished loops of the store (`coding-loop/FR-2191`),
  one group or one per value of the setting `--compare KEY` with each
  figure's change. `tune` sets a loop setting under a guard that keeps or
  reverts it (`coding-loop/FR-2192`).
  """
  use Mix.Task

  alias Lagrange.Loop.{Config, HostProfile}
  alias Lagrange.Loop.Stand.{Catalog, Live, Score, Tuning}

  @env ~w(LAGRANGE_LOOP_HOST LAGRANGE_VERDICTS GATEHOUSE_ACTOR GATEHOUSE_LOOP LAGRANGE_SESSION_ID)

  @impl Mix.Task
  def run(["run" | args]) do
    {opts, names} =
      OptionParser.parse!(args,
        strict: [scratch: :string, live: :boolean, budget: :float, model: :string]
      )

    scenarios = scenarios(names)
    live = live(opts)

    scratch =
      opts[:scratch] ||
        Path.join(System.tmp_dir!(), "lagrange-stand-#{System.unique_integer([:positive])}")

    results = with_repo(fn -> Enum.map(scenarios, &run_one(&1, scratch, live)) end)
    if opts[:scratch] == nil, do: File.rm_rf!(scratch)

    case Enum.count(results, &(&1.result != :pass)) do
      0 -> :ok
      n -> Mix.raise("#{n} of #{length(results)} stand scenario(s) failed")
    end
  end

  def run(["report" | args]) do
    {opts, _} =
      OptionParser.parse!(args, strict: [scenario: :string, window: :string, compare: :string])

    since = if w = opts[:window], do: DateTime.add(DateTime.utc_now(), -days(w), :day)

    with_repo(:kept, fn ->
      scores = Score.all(since: since, scenario: opts[:scenario])

      groups =
        if key = opts[:compare],
          do:
            scores
            |> Score.group(key)
            |> Enum.sort()
            |> Enum.map(fn {v, g} -> {"#{key}=#{v}", g} end),
          else: [{"all", scores}]

      summaries = for {label, g} <- groups, do: {label, Score.summary(g)}
      Enum.each(summaries, fn {label, s} -> Mix.shell().info(summary_line(label, s)) end)

      with [{a_label, a}, {b_label, b} | _] <- summaries do
        changes =
          for {f, _a, _b, d} <- Score.compare(a, b),
              do: "#{f} #{if d, do: signed(d), else: "-"}"

        Mix.shell().info("change #{a_label} -> #{b_label}: " <> Enum.join(changes, " "))
      end
    end)
  end

  def run(["tune", setting | args]) do
    {opts, _} = OptionParser.parse!(args, strict: [guard: :string, runs: :integer])
    guard = opts[:guard] || Mix.raise("tune needs --guard METRIC<=LIMIT")

    with [key, value] <- String.split(setting, "=", parts: 2),
         {:ok, event} <-
           with_repo(:kept, fn ->
             Tuning.open(File.cwd!(), key, value, guard, opts[:runs] || 10)
           end) do
      Mix.shell().info(
        "tuning #{key}=#{value} (was #{event.data["old"] || "unset"}) under #{guard} for #{event.data["runs"]} runs, baseline #{event.data["baseline"] || "-"}"
      )
    else
      {:error, reason} -> Mix.raise(reason)
      _ -> Mix.raise("tune takes KEY=VALUE")
    end
  end

  def run(_args) do
    Mix.raise("""
    usage: mix lagrange.stand run [SCENARIO...] [--scratch DIR] [--live --budget USD [--model M]]
           mix lagrange.stand report [--scenario NAME] [--window 14d] [--compare KEY]
           mix lagrange.stand tune KEY=VALUE --guard METRIC<=LIMIT [--runs N]\
    """)
  end

  # A live run (`coding-loop/FR-2190`): both flags, the world's one coder
  # model (`--model`, default haiku) priced by `loop: [budget: [prices:]]` or
  # the model table, and a sign-in that is no loop account's.
  defp live(opts) do
    if opts[:live] || opts[:budget] do
      unless opts[:live] && opts[:budget],
        do: Mix.raise("a live run needs both --live and --budget USD")

      root = File.cwd!()
      config = Config.load(root)
      prices = get_in(config, [:budget, :prices]) || %{}
      dir = System.get_env("CLAUDE_CONFIG_DIR")

      model = opts[:model] || "haiku"

      case Live.refusal(
             opts[:budget],
             [model, Catalog.fallback(model)],
             prices,
             dir,
             loop_dirs(root, config)
           ) do
        nil ->
          [
            adapter: Lagrange.Loop.Agent.Cli,
            prices: prices,
            budget: opts[:budget],
            model: model,
            spend: Live.spend(),
            config_dir: dir
          ]

        reason ->
          Mix.raise("the live run refused to start: " <> reason)
      end
    end
  end

  defp loop_dirs(root, config) do
    accounts =
      case HostProfile.load(root) do
        {:ok, profile} -> for a <- HostProfile.current_accounts(profile), a.dir, do: a.dir
        {:error, _} -> []
      end

    Enum.reject([config[:config_dir] | accounts], &is_nil/1)
  end

  defp days(window) do
    case Integer.parse(window) do
      {n, "d"} when n > 0 -> n
      _ -> Mix.raise("--window takes days, as 14d")
    end
  end

  defp summary_line(label, s) do
    few = if s.too_few, do: " (too few)", else: ""

    "#{label} runs #{s.runs}#{few} usd/landed #{s.usd_per_landed_task || "-"} " <>
      "sendbacks/change #{s.sendbacks_per_change || "-"} turns/run #{s.turns_per_run || "-"} " <>
      "wall_s/run #{s.wall_s_per_run || "-"} liveness #{s.liveness}"
  end

  defp signed(d) when d >= 0, do: "+#{d}"
  defp signed(d), do: "#{d}"

  defp scenarios([]), do: Catalog.all()

  defp scenarios(names) do
    for name <- names do
      Catalog.fetch(name) ||
        Mix.raise(
          "no stand scenario #{name}; known: #{Enum.map_join(Catalog.all(), ", ", & &1.name)}"
        )
    end
  end

  defp run_one(scenario, scratch, live) do
    dir = Path.join(scratch, scenario.name)
    File.rm_rf!(dir)
    File.mkdir_p!(dir)

    result =
      try do
        with_env(dir, fn -> Catalog.run(scenario, dir, if(live, do: [live: live], else: [])) end)
      after
        File.rm_rf!(dir)
      end

    Mix.shell().info(line(result))
    if result.failure, do: Mix.shell().info("  " <> result.failure)
    result
  end

  defp line(result) do
    open = if result.open, do: " (open: #{result.open})", else: ""
    usd = if result.usd, do: " usd #{result.usd}", else: ""

    "#{result.name} #{result.result} ticks #{result.ticks || "-"} spent #{result.spent}#{usd}#{open}"
  end

  defp with_env(dir, fun) do
    before = Map.new(@env, &{&1, System.get_env(&1)})

    put(%{
      "LAGRANGE_LOOP_HOST" => Path.join(dir, "no_loop_host.exs"),
      "LAGRANGE_VERDICTS" => Path.join([dir, "verdicts", "stream.jsonl"]),
      "GATEHOUSE_ACTOR" => "person",
      "GATEHOUSE_LOOP" => nil,
      "LAGRANGE_SESSION_ID" => nil
    })

    try do
      fun.()
    after
      put(before)
    end
  end

  defp put(env) do
    for {name, value} <- env,
        do: if(value, do: System.put_env(name, value), else: System.delete_env(name))
  end

  # A repo already running (a test's sandbox) is used as it is; otherwise
  # `report` and `tune` open the loop's database as it is, and `run` opens it
  # in a sandbox that rolls every record back.
  defp with_repo(mode \\ :rolled_back, fun) do
    repo = Lagrange.Loop.Repo

    cond do
      Process.whereis(repo) ->
        fun.()

      mode == :kept ->
        Mix.Task.run("app.config")
        {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex, :ash])
        {:ok, sup} = Supervisor.start_link([repo], strategy: :one_for_one)

        try do
          fun.()
        after
          Supervisor.stop(sup)
        end

      true ->
        sandboxed(repo, fun)
    end
  end

  defp sandboxed(repo, fun) do
    Mix.Task.run("app.config")
    {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex, :ash])

    {:ok, sup} =
      Supervisor.start_link([{repo, pool: Ecto.Adapters.SQL.Sandbox, pool_size: 10}],
        strategy: :one_for_one
      )

    :ok = Ecto.Adapters.SQL.Sandbox.checkout(repo, ownership_timeout: :infinity)
    Ecto.Adapters.SQL.Sandbox.mode(repo, {:shared, self()})

    try do
      fun.()
    after
      Ecto.Adapters.SQL.Sandbox.checkin(repo)
      Supervisor.stop(sup)
    end
  end
end
