defmodule Lagrange.Engine.PipelineStageBaselineTest do
  @moduledoc "`agents/FR-395/S3`: no baselined stage vanishes without a retirement."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Pipelines

  @baseline Path.expand("../../../../../ops/baselines/pipeline_stages.tsv", __DIR__)

  defp baseline do
    @baseline
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.reject(&String.starts_with?(&1, "#"))
    |> Enum.map(&String.split(&1, "\t"))
    |> Enum.group_by(
      fn [pipeline, _stage] -> String.to_atom(pipeline) end,
      fn [_pipeline, stage] -> String.to_atom(stage) end
    )
  end

  @tag subject: "Lagrange.Engine.Pipeline/every-declared-stage-baseline"
  test "every declared stage is in the baseline" do
    baseline = baseline()

    for pipeline <- Pipelines.names(), stage <- Lagrange.Engine.Pipeline.role_names(pipeline) do
      assert stage in Map.get(baseline, pipeline, []),
             "#{pipeline}/#{stage} is declared but not in ops/baselines/pipeline_stages.tsv"
    end
  end
end
