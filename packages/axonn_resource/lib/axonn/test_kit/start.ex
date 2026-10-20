if Mix.env() == :test do
  defmodule Axonn.TestKit do
    @moduledoc """
    A suite's start (`testing/FR-031`): `start/1` excludes each tier the suite
    does not name or whose switch or probe is off, refuses a tag that looks
    like a tier no registry declares, and runs the shared start-up. A step
    whose module the suite does not load is skipped.
    """

    alias Axonn.TestKit.Tiers

    @root Path.expand("../../../../..", __DIR__)
    @idle_db Axonn.TestKit.IdleDb
    @pool_waits Axonn.TestKit.PoolWaits
    @compile {:no_warn_undefined,
              [@idle_db, @pool_waits, Ops.TestClosure.Recorder, Ecto.Adapters.SQL.Sandbox]}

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
        Keyword.merge([exclude: excluded, formatters: formatters], Keyword.get(opts, :exunit, []))
      )

      Mix.shell(Axonn.TestKit.Shell)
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
          Declare a tier in Axonn.TestKit.Tiers or ops/tiers.exs (testing/FR-031).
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
      recorder = Path.join(@root, "ops/lib/test_closure/recorder.ex")

      if env["AXONN_TEST_PASSES"] && File.regular?(recorder) do
        Code.require_file(recorder)
        Ops.TestClosure.Recorder.attach()
      end
    end
  end
end
