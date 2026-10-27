if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.Coverage do
    @moduledoc """
    The declarations of a pipeline no driven run reached (`engine/FR-448`):
    stages by role, checks by verdict, gates by kind, artifacts by type.
    """
    @moduledoc tier: :internal

    alias Lagrange.Engine.Pipeline.Info
    alias Lagrange.Engine.Test.Report

    @type unreached :: %{stages: [atom()], checks: [atom()], gates: [atom()], artifacts: [atom()]}

    @doc "What `pipeline` declares that none of `reports` reached."
    @spec unreached(module(), [Report.t()]) :: unreached()
    def unreached(pipeline, reports) do
      declared = declared(pipeline)
      reached = reached(reports)
      Map.new(declared, fn {kind, names} -> {kind, names -- reached[kind]} end)
    end

    @doc false
    @spec declared(module()) :: unreached()
    def declared(pipeline) do
      %{
        stages: pipeline |> Info.stages() |> Enum.map(& &1.role) |> Enum.uniq(),
        checks: pipeline |> Info.checks() |> own_names(),
        gates: pipeline |> Info.gates() |> own_names(),
        artifacts: pipeline |> Info.artifacts() |> own_names()
      }
    end

    defp own_names(entities),
      do:
        for(%{name: name} = entity <- entities, !Map.get(entity, :shared?), uniq: true, do: name)

    defp reached(reports) do
      %{
        stages: for(report <- reports, stage <- report.stages, uniq: true, do: stage.role),
        checks: for(report <- reports, verdict <- report.verdicts, uniq: true, do: verdict.check),
        gates: for(report <- reports, gate <- report.gates, uniq: true, do: gate.kind),
        artifacts:
          for(report <- reports, artifact <- report.artifacts, uniq: true, do: artifact.type)
      }
    end
  end
end
