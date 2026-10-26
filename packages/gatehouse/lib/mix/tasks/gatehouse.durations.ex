defmodule Mix.Tasks.Gatehouse.Durations do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints recorded test durations"
  @moduledoc """
  Prints the 25 slowest recorded test files, or with `--tests` the 25 slowest
  tests.

      mix gatehouse.durations
      mix gatehouse.durations --tests
  """
  use Mix.Task

  alias Gatehouse.Tests.Store

  @impl Mix.Task
  def run(args) do
    store = Store.default(Gatehouse.Config.root())

    {label, times} =
      if "--tests" in args,
        do: {"test", Store.test_durations(store)},
        else: {"file", Store.durations(store, :plain)}

    times
    |> Enum.sort_by(&elem(&1, 1), :desc)
    |> Enum.take(25)
    |> Enum.each(fn {name, ms} -> Mix.shell().info("#{ms} ms  #{label}  #{name}") end)
  end
end
