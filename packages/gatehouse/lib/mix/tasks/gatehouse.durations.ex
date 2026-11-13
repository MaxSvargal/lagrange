defmodule Mix.Tasks.Gatehouse.Durations do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints recorded test durations"
  @moduledoc """
  Prints the 25 slowest recorded test files, or with `--tests` the 25 slowest
  tests, or with `--serial` the 25 modules that add most to a run's wall time
  (`testing/FR-1245`).

      mix gatehouse.durations
      mix gatehouse.durations --tests
      mix gatehouse.durations --serial [--cases N]

  `--cases` is the `--max-cases` of a lane, else the one the last test step
  recorded. `--root` and `--store` name the checkout and the store.
  """
  use Mix.Task

  alias Gatehouse.Tests.{SerialReport, Store}

  @rows 25

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [
          tests: :boolean,
          serial: :boolean,
          cases: :integer,
          root: :string,
          store: :string
        ]
      )

    root = opts[:root] || Gatehouse.Config.root()
    store = opts[:store] || Store.default(root)

    cond do
      opts[:serial] -> serial(store, root, opts[:cases])
      opts[:tests] -> list("test", Store.test_durations(store))
      true -> list("file", Store.durations(store, :plain))
    end

    :ok
  end

  defp serial(store, root, cases) do
    cases = cases || SerialReport.recorded_cases(store, 2)

    store
    |> SerialReport.rows(root, cases)
    |> Enum.take(@rows)
    |> SerialReport.lines()
    |> Enum.each(fn line -> Mix.shell().info(line) end)
  end

  defp list(label, times) do
    times
    |> Enum.sort_by(&elem(&1, 1), :desc)
    |> Enum.take(@rows)
    |> Enum.each(fn {name, ms} -> Mix.shell().info("#{ms} ms  #{label}  #{name}") end)
  end
end
