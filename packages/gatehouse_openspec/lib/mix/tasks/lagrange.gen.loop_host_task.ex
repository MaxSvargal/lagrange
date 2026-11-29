defmodule Mix.Tasks.Lagrange.Gen.LoopHostTask do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Writes a loop_host role task, unit templates and test"
  @moduledoc """
  Writes a loop_host role task, unit templates and test (`Gatehouse.OpenSpec.Gen`): ids come from
  `mix gatehouse.openspec.id_next`, every test stub fails until its body is
  written, and what is left to write is printed. An existing file is never
  overwritten.

      mix lagrange.gen.loop_host_task NAME --change CHANGE
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Gatehouse.OpenSpec.Gen.cli("loop_host_task", argv)
end
