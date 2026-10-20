defmodule AxonnTestKit do
  @moduledoc """
  The test kit for an application on `axonn_app` (`testing/FR-055`), whose
  public surface is `surface/0`; anything else is internal. A suite's start
  (`testing/FR-031`): `start/1` excludes each tier the suite
  does not name or whose switch or probe is off, refuses a tag that looks
  like a tier no registry declares, and runs the shared start-up. A step
  whose module the suite does not load is skipped.
  """

  alias AxonnTestKit.Tiers

  @idle_db AxonnTestKit.IdleDb
  @pool_waits AxonnTestKit.PoolWaits
  @compile {:no_warn_undefined,
            [@idle_db, @pool_waits, Ops.TestClosure.Recorder, Ecto.Adapters.SQL.Sandbox]}

  @surface [
    %{
      entry: {:use, AxonnTestKit.DataCase},
      practice: "owner-per-test",
      replaces: [:shared_mode, :on_exit_teardown],
      example: "test/examples/data_case_test.exs"
    },
    %{
      entry: {:use, AxonnTestKit.ConnCase},
      practice: "lowest-layer",
      replaces: [:browser_test],
      example: "test/examples/conn_case_test.exs"
    },
    %{
      entry: {AxonnTestKit.Config, :with_config, 2},
      practice: "explicit-collaborators",
      replaces: [:put_env],
      example: "test/examples/with_config_test.exs"
    },
    %{
      entry: {AxonnTestKit.Config, :without_config, 2},
      practice: "explicit-collaborators",
      replaces: [:put_env],
      example: "test/examples/with_config_test.exs"
    },
    %{
      entry: {AxonnTestKit.Env, :with_env, 1},
      practice: "explicit-environment",
      replaces: [:os_env],
      example: "test/examples/with_env_test.exs"
    },
    %{
      entry: {AxonnTestKit.Clock, :freeze, 1},
      practice: "a-clock-you-move",
      replaces: [:wall_clock, :sleep],
      example: "test/examples/clock_test.exs"
    },
    %{
      entry: {AxonnTestKit.Clock, :advance, 1},
      practice: "a-clock-you-move",
      replaces: [:wall_clock, :sleep],
      example: "test/examples/clock_test.exs"
    },
    %{
      entry: {AxonnTestKit.Events, :listen, 1},
      practice: "wait-on-events",
      replaces: [:polls, :sleep],
      example: "test/examples/events_test.exs"
    },
    %{
      entry: {AxonnTestKit.Events, :assert_event, 2},
      practice: "wait-on-events",
      replaces: [:polls, :sleep],
      example: "test/examples/events_test.exs"
    },
    %{
      entry: {AxonnTestKit.Events, :refute_event, 2},
      practice: "wait-on-events",
      replaces: [:polls, :sleep],
      example: "test/examples/events_test.exs"
    },
    %{
      entry: {AxonnTestKit.Ports, :stub_port, 2},
      practice: "explicit-collaborators",
      replaces: [:process_internals, :put_env],
      example: "test/examples/ports_test.exs"
    },
    %{
      entry: {AxonnTestKit.Ports, :expect_port, 3},
      practice: "explicit-collaborators",
      replaces: [:process_internals, :put_env],
      example: "test/examples/ports_test.exs"
    },
    %{
      entry: {AxonnTestKit.Seed, :seed!, 2},
      practice: "seed-state-directly",
      replaces: [:action_chains],
      example: "test/examples/seed_test.exs"
    },
    %{
      entry: {:tag, :quarantine},
      doc: AxonnTestKit.Tiers,
      practice: "quarantine-with-an-owner",
      replaces: [:retry, :skip],
      example: "test/examples/quarantine_test.exs"
    },
    %{
      entry: {AxonnTestKit, :start, 1},
      practice: "declared-tiers",
      replaces: [:ad_hoc_excludes],
      example: "test/test_helper.exs"
    }
  ]

  @doc """
  The kit's public surface (`testing/FR-055`): one row per entry, naming the
  entry (`{module, function, arity}`, `{:use, module}` or `{:tag, tag}`), the
  practice it serves (an anchor in the framework's testing practices), the
  hygiene rules it replaces and its example test.
  """
  @spec surface() :: [map()]
  def surface, do: @surface

  @doc """
  Starts ExUnit for a suite. Options: `repos:`, `tiers:` (the tags it may
  hold), `probes:` (a tag's probe replaced, `fn env -> boolean end`),
  `exunit:` (further `ExUnit.start/1` options), the suite's `reaper:`,
  `guard:` and `watchdog:` modules, `after:` (a zero-arity function run
  after the shared steps) and `sandbox:` (the mode each repo's SQL sandbox
  takes after it, before the mutant loader).
  """
  @spec start(keyword()) :: :ok
  def start(opts \\ []) do
    env = System.get_env()
    check_tags!(Path.wildcard("test/**/*_test.exs"))
    repos = Keyword.get(opts, :repos, [])
    {reaper, guard, watchdog} = {opts[:reaper], opts[:guard], opts[:watchdog]}

    if reaper, do: reap(reaper)

    excluded = exclusions(opts, env)
    banner(excluded)

    if guard,
      do:
        guard.install(
          hosts: Enum.flat_map(repos, &List.wrap(&1.config()[:hostname])),
          excluded: excluded
        )

    formatters = [ExUnit.CLIFormatter | List.wrap(watchdog)]

    ExUnit.start(
      Keyword.merge(
        [exclude: excluded, formatters: formatters, assert_receive_timeout: 1_000],
        Keyword.get(opts, :exunit, [])
      )
    )

    Mix.shell(AxonnTestKit.Shell)
    if watchdog, do: ExUnit.after_suite(&watchdog.after_suite/1)
    if repos != [] and Code.ensure_loaded?(@idle_db), do: @idle_db.attach(repos)
    if repos != [] and Code.ensure_loaded?(@pool_waits), do: @pool_waits.attach(repos)
    record(env)
    if fun = opts[:after], do: fun.()
    if mode = opts[:sandbox], do: Enum.each(repos, &Ecto.Adapters.SQL.Sandbox.mode(&1, mode))
    if mutant = env["AXONN_MUTANT"], do: Code.require_file(mutant)
    :ok
  end

  @doc false
  @spec exclusions(keyword(), map()) :: [atom()]
  def exclusions(opts, env) do
    named = Keyword.get(opts, :tiers, [])
    probes = Map.new(Keyword.get(opts, :probes, []))

    for tier <- Tiers.all(),
        not (tier.tag in named and Tiers.on?(tier, env, probes)),
        do: tier.tag
  end

  @doc "Whether this run includes `tag`."
  @spec on?(atom()) :: boolean()
  def on?(tag), do: tag not in Keyword.get(ExUnit.configuration(), :exclude, [])

  @doc false
  @spec check_tags!([Path.t()]) :: :ok
  def check_tags!(paths) do
    declared = Enum.map(Tiers.tags(), &Atom.to_string/1)

    case for(
           path <- paths,
           tag <- tags(File.read!(path)),
           undeclared?(tag, declared),
           do: {path, tag}
         ) do
      [] ->
        :ok

      found ->
        raise ArgumentError, """
        #{Enum.map_join(found, "\n", fn {path, tag} -> "#{path}: :#{tag} is not a declared tier" end)}
        Declared tiers: #{Enum.map_join(declared, ", ", &":#{&1}")}
        Declare a tier in AxonnTestKit.Tiers or ops/tiers.exs (testing/FR-031).
        """
    end
  end

  defp tags(source) do
    for [_, rest] <-
          Regex.scan(~r/^[ \t]*@(?:moduletag|describetag|tag)[ \t]+([^\n]*)/m, source),
        tag <- tag_names(rest),
        uniq: true,
        do: tag
  end

  defp tag_names(":" <> rest), do: rest |> String.split(~r/[^\w]/, parts: 2) |> Enum.take(1)

  defp tag_names(rest),
    do: for([_, key] <- Regex.scan(~r/(\w+):[ \t]*true\b/, rest), do: key)

  defp undeclared?(tag, declared) do
    tag not in declared and
      (String.starts_with?(tag, "integration_") or
         Enum.any?(declared, &(String.jaro_distance(&1, tag) >= 0.9)))
  end

  defp reap(reaper) do
    case reaper.reap_stale!() do
      [] ->
        :ok

      reaped ->
        IO.puts(
          "\e[33mreaped #{length(reaped)} stale test sandbox container(s) left by an earlier run.\e[0m"
        )
    end
  end

  defp banner([]), do: :ok

  defp banner(excluded),
    do:
      IO.puts(
        "\e[33mskipping #{Enum.map_join(excluded, ", ", &":#{&1}")} tests -- tiers off in this run.\e[0m"
      )

  defp record(env) do
    recorder = Tiers.project_file("ops/lib/test_closure/recorder.ex")

    if env["AXONN_TEST_PASSES"] && recorder do
      Code.require_file(recorder)
      Ops.TestClosure.Recorder.attach()
    end
  end
end
