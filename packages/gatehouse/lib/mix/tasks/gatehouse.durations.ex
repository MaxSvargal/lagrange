defmodule Mix.Tasks.Gatehouse.Durations do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints recorded test durations"
  @moduledoc """
  Prints the 25 slowest recorded test files, or with `--tests` the 25 slowest
  tests, or with `--serial` the 25 modules that add most to a run's wall time
  (`testing/FR-1245`), or with `--predictions` each directory's recorded
  lanes, their median actual over predicted time and the share within the
  prediction factor (`testing/FR-1244`).

      mix gatehouse.durations
      mix gatehouse.durations --tests
      mix gatehouse.durations --serial [--cases N]
      mix gatehouse.durations --predictions [--factor F]
      mix gatehouse.durations --store

  `--cases` is the `--max-cases` of a lane, else the one the last test step
  recorded. `--factor` is the prediction factor, else `tests: [targets:
  [prediction_factor:]]`, else 2. `--root` and `--store PATH` name the
  checkout and the store; `--store` with no path prints the store directory
  a run of this checkout uses (`testing/FR-1505`).
  """
  use Mix.Task

  alias Gatehouse.Tests.{Prediction, SerialReport, Settings, Store}

  @rows 25

  @impl Mix.Task
  def run(args) do
    {where?, args} = bare_store(args)

    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [
          tests: :boolean,
          serial: :boolean,
          predictions: :boolean,
          factor: :float,
          cases: :integer,
          root: :string,
          store: :string
        ]
      )

    root = opts[:root] || Gatehouse.Config.root()
    store = opts[:store] || Store.default(root)

    cond do
      where? -> Mix.shell().info(store)
      opts[:serial] -> serial(store, root, opts[:cases])
      opts[:predictions] -> predictions(store, opts[:factor] || factor(root))
      opts[:tests] -> list("test", Store.test_durations(store))
      true -> list("file", Store.durations(store, :plain))
    end

    :ok
  end

  defp bare_store(args) do
    case Enum.split_while(args, &(&1 != "--store")) do
      {before, ["--store"]} -> {true, before}
      {before, ["--store", "-" <> _ = next | rest]} -> {true, before ++ [next | rest]}
      _ -> {false, args}
    end
  end

  defp serial(store, root, cases) do
    cases = cases || SerialReport.recorded_cases(store, 2)

    store
    |> SerialReport.rows(root, cases)
    |> Enum.take(@rows)
    |> SerialReport.lines()
    |> Enum.each(fn line -> Mix.shell().info(line) end)
  end

  defp factor(root) do
    targets = if File.regular?(Gatehouse.Config.path(root)), do: Settings.get(root).targets
    Keyword.get(targets || [], :prediction_factor, 2)
  end

  defp predictions(store, factor) do
    case Prediction.accuracy(store, factor) do
      [] ->
        Mix.shell().info("no lane prediction is recorded")

      rows ->
        Mix.shell().info(
          "prediction factor #{factor}: lanes, median actual over predicted, share within"
        )

        for {dir, lanes, ratio, share} <- rows do
          Mix.shell().info(
            "#{dir}: #{lanes} lanes, median ratio #{ratio}, #{round(share * 100)}% within the factor"
          )
        end
    end
  end

  defp list(label, times) do
    times
    |> Enum.sort_by(&elem(&1, 1), :desc)
    |> Enum.take(@rows)
    |> Enum.each(fn {name, ms} -> Mix.shell().info("#{ms} ms  #{label}  #{name}") end)
  end
end
