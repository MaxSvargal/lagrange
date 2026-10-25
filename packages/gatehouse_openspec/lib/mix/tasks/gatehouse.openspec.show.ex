defmodule Mix.Tasks.Gatehouse.Openspec.Show do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints a requirement with its linked tests, or a capability's index"
  @moduledoc """
  Prints one living requirement or scenario with the tests that link each
  scenario and the active changes that name it, or one line per requirement
  of a capability.

      mix gatehouse.openspec.show studio/FR-326
      mix gatehouse.openspec.show studio/FR-326/S2
      mix gatehouse.openspec.show studio-canvas
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    query =
      case argv do
        [query] -> query
        _ -> Mix.raise("usage: mix gatehouse.openspec.show ID|CAPABILITY")
      end

    case Gatehouse.OpenSpec.Show.render(Gatehouse.Config.root(), query) do
      {:ok, text} -> Mix.shell().info(text)
      {:error, message} -> Mix.raise("gatehouse.openspec.show: " <> message)
    end
  end
end
