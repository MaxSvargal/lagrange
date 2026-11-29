defmodule Mix.Tasks.Lagrange.Gen.GateEntry do
  @shortdoc "Writes a lagrange-lane-gate entry test and the arm to add"
  @moduledoc """
  Writes a lagrange-lane-gate entry test and the arm to add (`Ops.Gen`): ids come from
  `mix gatehouse.openspec.id_next`, every test stub fails until its body is
  written, and what is left to write is printed. An existing file is never
  overwritten.

      mix lagrange.gen.gate_entry NAME --change CHANGE
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Ops.Gen.cli("gate_entry", argv)
end
