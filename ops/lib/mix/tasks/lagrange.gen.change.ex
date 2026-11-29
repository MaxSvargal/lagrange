defmodule Mix.Tasks.Lagrange.Gen.Change do
  @shortdoc "Writes a draft change skeleton with ids, delta spec, contract and failing test"
  @moduledoc """
  Writes a draft change skeleton with ids, delta spec, contract and failing test (`Ops.Gen`): ids come from
  `mix gatehouse.openspec.id_next`, every test stub fails until its body is
  written, and what is left to write is printed. An existing file is never
  overwritten.

      mix lagrange.gen.change NAME --capability CAP --requirements N --test PATH --app APP --level L --stream S
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Ops.Gen.cli("change", argv)
end
