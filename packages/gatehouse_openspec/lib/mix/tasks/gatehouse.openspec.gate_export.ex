defmodule Mix.Tasks.Gatehouse.Openspec.GateExport do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Writes the settings the plugin's person gate reads"
  @moduledoc """
  Writes `openspec: [person_gated:, standing_permissions:]` of
  `.gatehouse.exs` to `_build/gatehouse_person_gate.json`, with the hash of
  the file, for the plugin's `person-gate.sh` (`verification/FR-1139`).

      mix gatehouse.openspec.gate_export
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv),
    do:
      Mix.shell().info("wrote " <> Gatehouse.OpenSpec.PersonGate.export(Gatehouse.Config.root()))
end
