if Mix.env() == :test do
  defmodule Lagrange.Examples.Formatter do
    @moduledoc """
    An ExUnit formatter that prints, when the suite finishes, the declared
    outcomes no loaded companion covers, the examples report and the
    overlap registry (`verification/FR-003`, `verification/FR-010`,
    `verification/FR-011`), and each action whose generated base could not be
    built or is not run (`verification/FR-059`). A test key held by two
    modules fails the run under `LAGRANGE_PREPUSH`.
    """
    use Boundary,
      top_level?: true,
      deps: [Lagrange.Examples.Coverage, Lagrange.Examples.Overlap, Lagrange.Examples.Report]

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
      suites = domain_suites()
      IO.puts(unbuildable(Enum.flat_map(suites, & &1.__lagrange_unbuildable__())))
      IO.puts(skipped(Enum.flat_map(suites, & &1.__lagrange_skipped__())))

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
          function_exported?(module, :__lagrange_skipped__, 0),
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
