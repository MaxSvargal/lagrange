defmodule Mix.Tasks.Ops.ReferenceLayers do
  @shortdoc "Prints each Ash relationship that points to a higher layer"

  @moduledoc """
  Print every Ash relationship that points to a higher layer, and with
  `--check` fail on one (`platform/FR-032`). From the repository root:

      mix ops.reference_layers [--check]

  Foreign keys need the migrated database and are the axonn suite's
  (`apps/axonn/test/platform/reference_layers_test.exs`, `platform/FR-033`).
  """
  use Mix.Task

  alias Ops.ReferenceLayers

  @requirements ["app.config"]

  @impl Mix.Task
  def run(argv) do
    domains = Application.fetch_env!(:axonn, :ash_domains)
    references = ReferenceLayers.relationships(domains)

    reverse =
      ReferenceLayers.reverse(
        ReferenceLayers.without_ported(references),
        &ReferenceLayers.module_layer/1
      )

    cond do
      reverse == [] ->
        IO.puts(
          "reference_layers: #{length(references)} relationships, none points to a higher layer"
        )

      "--check" in argv ->
        Mix.raise("""
        reference_layers: #{length(reverse)} relationship(s) point to a higher layer:
        #{ReferenceLayers.format(reverse)}
        """)

      true ->
        IO.puts(ReferenceLayers.format(reverse))
    end
  end
end
