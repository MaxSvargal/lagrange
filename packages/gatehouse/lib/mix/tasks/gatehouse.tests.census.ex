defmodule Mix.Tasks.Gatehouse.Tests.Census do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Counts the test files per package that stand in for a tool or drive a real one"
  @moduledoc """
  Prints one row per package of the checkout, or of `ROOT`: its test files,
  those with a boundary stand-in, those driving real git, mix or Postgres,
  and those tagged `real_boundary` (`coding-loop/FR-1907`).

      mix gatehouse.tests.census [ROOT]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    root =
      case argv do
        [root | _] -> root
        [] -> Gatehouse.Config.root()
      end

    root |> Gatehouse.Tests.Census.rows() |> Gatehouse.Tests.Census.render() |> IO.write()
  end
end
