if Mix.env() == :test do
  defmodule Lagrange.Examples.Formatter do
    @moduledoc """
    An ExUnit formatter that prints, when the suite finishes, the declared
    outcomes no loaded companion covers, the examples report and the
    overlap registry (`verification/FR-003`, `verification/FR-010`,
    `verification/FR-011`), and each action whose generated base could not be
    built or is not run (`verification/FR-059`). Per registered domain suite it prints
    what the suite could not check: the actions not built, the rows skipped
    with their reasons and the declared outcomes no example covers, then the
    domains the mount leaves out (`report-what-the-kit-could-not-check`).
    `LagrangeTestKit` registers it whenever it is loaded. A test key held by two
    modules fails the run under `LAGRANGE_PREPUSH`.
    """
    @moduledoc tier: :internal
    use GenServer

    alias Lagrange.Examples.{Coverage, Overlap, Report}

    @impl true
    def init(opts), do: {:ok, {Keyword.get_lazy(opts, :app, &app/0), MapSet.new()}}

    @impl true
    def handle_cast({:module_finished, %ExUnit.TestModule{name: module}}, {app, ran}),
      do: {:noreply, {app, MapSet.put(ran, module)}}

    def handle_cast({:suite_finished, _times}, {app, ran}) do
      companions = Coverage.companions()

      IO.puts(
        summary(
          Coverage.uncovered(Coverage.resources(app), companions),
          Report.counts(companions)
        )
      )

      tests = MapSet.to_list(ran)
      duplicates = Overlap.duplicates(tests)
      IO.puts(overlap(duplicates, length(Overlap.unkeyed(tests))))
      IO.puts(report(Enum.map(domain_suites(), &unchecked(&1, companions))))
      IO.puts(unmounted(Application.get_env(:lagrange_test_kit, :unmounted)))

      if duplicates != [] and System.get_env("LAGRANGE_PREPUSH") do
        System.at_exit(fn _status -> exit({:shutdown, 1}) end)
      end

      {:noreply, {app, ran}}
    end

    def handle_cast(_event, state), do: {:noreply, state}

    @doc false
    @spec summary([String.t()], map()) :: String.t()
    def summary(uncovered, counts) do
      lines = Enum.map(uncovered, &"  #{&1}")

      Enum.join(
        [
          "\nExamples: #{counts.examples}, derived: #{counts.derived}, setup escapes: #{counts.setup}, untested: #{counts.untested}",
          "Declared outcomes with no companion: #{length(uncovered)}" | lines
        ],
        "\n"
      )
    end

    @doc "The printed actions whose generated base could not be built, each with its reason."
    @spec unbuildable([{String.t(), String.t()}]) :: String.t()
    def unbuildable(entries), do: entries("Actions with no buildable base", entries)

    @doc "The printed actions whose generated base is not run, each with its reason."
    @spec skipped([{String.t(), String.t()}]) :: String.t()
    def skipped(entries), do: entries("Actions whose base is not run", entries)

    @doc """
    What one domain suite could not check: `%{domain:, unbuilt:, skipped:, outcomes:}`, the
    actions whose base could not be built, the skipped rows with their reasons and the
    declared outcomes no example covers.
    """
    @spec unchecked(module(), [module()]) :: map()
    def unchecked(suite, companions) do
      %{
        domain: suite.__lagrange_domain__(),
        unbuilt: suite.__lagrange_unbuildable__(),
        skipped: suite.__lagrange_skipped__(),
        outcomes:
          Coverage.uncovered_outcomes(
            suite.__lagrange_resources__(),
            suite.__lagrange_skip_keys__(),
            companions
          )
      }
    end

    @doc """
    The printed report of what the derived suites could not check, per domain
    (`report-what-the-kit-could-not-check`): counts first, then each row.
    """
    @spec report([map()]) :: String.t()
    def report(rows) do
      domains =
        rows
        |> Enum.group_by(& &1.domain)
        |> Enum.sort_by(fn {domain, _} -> inspect(domain) end)
        |> Enum.map(fn {domain, rows} -> domain(domain, rows) end)

      Enum.join(
        ["What the derived suites could not check: #{length(domains)} domains" | domains],
        "\n"
      )
    end

    defp domain(domain, rows) do
      unbuilt = rows |> Enum.flat_map(& &1.unbuilt) |> Enum.uniq()
      skipped = rows |> Enum.flat_map(& &1.skipped) |> Enum.uniq()
      outcomes = rows |> Enum.flat_map(& &1.outcomes) |> Enum.uniq()

      Enum.join(
        [
          "  #{inspect(domain)}: not built #{length(unbuilt)}, skipped #{length(skipped)}, " <>
            "outcomes uncovered #{length(outcomes)}"
          | Enum.map(unbuilt, fn {key, reason} -> "    not built #{key}: #{reason}" end) ++
              Enum.map(skipped, fn {key, reason} -> "    skipped #{key}: #{reason}" end) ++
              Enum.map(outcomes, fn {key, outcome} ->
                "    outcome uncovered #{key} #{inspect(outcome)}"
              end)
        ],
        "\n"
      )
    end

    @doc "The printed domains the mount leaves out, with the config's reason."
    @spec unmounted({[module()], String.t() | nil} | nil) :: String.t()
    def unmounted({domains, reason}) when domains != [] do
      Enum.join(
        [
          "Domains the mount leaves out: #{length(domains)} (#{reason || "no reason given"})"
          | Enum.map(domains, &"  #{inspect(&1)}")
        ],
        "\n"
      )
    end

    def unmounted(_none), do: "Domains the mount leaves out: 0"

    defp entries(title, entries) do
      entries = Enum.uniq(entries)
      lines = for {key, reason} <- entries, do: "  #{key}: #{reason}"
      Enum.join(["#{title}: #{length(entries)}" | lines], "\n")
    end

    defp app,
      do:
        Lagrange.Config.get_env(:lagrange_engine, Lagrange.Examples, [])[:app] ||
          Mix.Project.config()[:app]

    defp domain_suites do
      for {module, _} <- :code.all_loaded(),
          function_exported?(module, :__lagrange_domain__, 0),
          module.__lagrange_registered__(),
          do: module
    end

    @doc false
    @spec overlap([{String.t(), [{module(), atom()}]}], non_neg_integer()) :: String.t()
    def overlap(duplicates, unkeyed) do
      lines =
        Enum.flat_map(duplicates, fn {key, tests} ->
          [
            "  #{key}"
            | Enum.map(tests, fn {module, name} -> "    #{inspect(module)} #{name}" end)
          ]
        end)

      Enum.join(
        [
          "Test keys held by two modules: #{length(duplicates)}, unkeyed tests: #{unkeyed}"
          | lines
        ],
        "\n"
      )
    end
  end
end
