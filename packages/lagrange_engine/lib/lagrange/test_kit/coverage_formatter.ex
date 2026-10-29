if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.CoverageFormatter do
    @moduledoc """
    An ExUnit formatter that collects every `Lagrange.Engine.Test.Report` the
    suite reads and prints, when the suite finishes, what each pipeline
    declares that no report reached (`engine/FR-448`).
    """
    @moduledoc tier: :internal
    use GenServer

    alias Lagrange.Engine.Test.Coverage

    @table __MODULE__

    @doc false
    @spec collect(Lagrange.Engine.Test.Report.t()) :: :ok
    def collect(report) do
      if :ets.whereis(@table) != :undefined do
        :ets.insert(@table, {System.unique_integer([:monotonic]), report})
      end

      :ok
    end

    @impl true
    def init(opts) do
      :ets.new(@table, [:named_table, :public, :ordered_set])
      {:ok, Keyword.get(opts, :pipelines, configured())}
    end

    @impl true
    def handle_cast({:suite_finished, _times}, pipelines) do
      reports =
        for {_at, report} <- :ets.tab2list(@table),
            do: {Lagrange.Engine.Pipelines.for_run(report.run), report}

      for pipeline <- Enum.uniq(pipelines ++ Enum.map(reports, &elem(&1, 0))) do
        own = for {^pipeline, report} <- reports, do: report
        IO.puts("\n#{inspect(pipeline)}: #{inspect(Coverage.unreached(pipeline, own))}")
      end

      {:noreply, pipelines}
    end

    def handle_cast(_event, pipelines), do: {:noreply, pipelines}

    defp configured do
      (System.get_env("LAGRANGE_ENGINE_TEST_COVERAGE") ||
         System.get_env("AXONN_ENGINE_TEST_COVERAGE", ""))
      |> String.split(",", trim: true)
      |> Enum.map(&Module.concat([&1]))
    end
  end
end
