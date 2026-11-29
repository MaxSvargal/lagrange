defmodule Mix.Tasks.Lagrange.Gen.GateEntry do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Writes a lagrange-lane-gate entry test and the arm to add"
  @moduledoc """
  Writes a lagrange-lane-gate entry test and the arm to add (`Gatehouse.OpenSpec.Gen`): ids come from
  `mix gatehouse.openspec.id_next`, every test stub fails until its body is
  written, and what is left to write is printed. An existing file is never
  overwritten.

      mix lagrange.gen.gate_entry NAME --change CHANGE
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Gatehouse.OpenSpec.Gen.cli("gate_entry", argv)
end
