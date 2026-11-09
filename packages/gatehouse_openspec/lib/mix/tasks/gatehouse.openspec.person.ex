defmodule Mix.Tasks.Gatehouse.Openspec.Person do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Deprecated: mix gatehouse.needs_person --here"
  @moduledoc """
  Deprecated alias of `mix gatehouse.needs_person --here`
  (`verification/FR-1119`): prints the open person items of the
  checkout's working tree and a line naming the new task.

      mix gatehouse.openspec.person
      mix gatehouse.openspec.person --json
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    Mix.shell().error(
      "mix gatehouse.openspec.person is deprecated: run `mix gatehouse.needs_person --here`"
    )

    Mix.Task.run("gatehouse.needs_person", ["--here" | args])
  end
end
