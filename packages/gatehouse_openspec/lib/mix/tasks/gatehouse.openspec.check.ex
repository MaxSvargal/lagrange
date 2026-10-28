defmodule Mix.Tasks.Gatehouse.Openspec.Check do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Runs every OpenSpec process check"
  @moduledoc """
  Runs each check of `Gatehouse.OpenSpec.checks/0` over the `openspec:` tree
  `.gatehouse.exs` configures, prints every finding and raises when a
  blocking check found any.

      mix gatehouse.openspec.check
  """
  use Mix.Task

  @impl Mix.Task
  def run(_args) do
    root = Gatehouse.Config.root()
    Mix.Task.run("gatehouse.openspec.schemas")

    failed =
      for check <- Gatehouse.OpenSpec.checks(),
          {status, text} = Gatehouse.Gates.run_check(check, root),
          text != "" || status == :failed,
          reduce: [] do
        acc ->
          name = inspect(check)
          Mix.shell().info("#{name}:\n#{text}")
          if status == :failed, do: [name | acc], else: acc
      end

    case failed do
      [] -> Mix.shell().info("openspec: clean")
      names -> Mix.raise("openspec: #{names |> Enum.reverse() |> Enum.join(", ")} failed")
    end
  end
end
