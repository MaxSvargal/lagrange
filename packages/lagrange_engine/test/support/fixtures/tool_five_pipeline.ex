defmodule Lagrange.Engine.Test.ToolFivePipeline do
  @moduledoc """
  Five tool stages in a row, the baseline `test/bench/flow_overhead.exs`
  times (`agents/FR-469`). Registered in `config/test.exs` only.
  """
  use Lagrange.Engine.Pipeline.Dsl

  pipeline_name(:tool_five)

  roles do
    for name <- [:t1, :t2, :t3, :t4, :t5] do
      role(name,
        label: "Tool #{name}",
        description: "Runs the counting tool.",
        not_implemented: "a probe: its stage runs a tool"
      )
    end
  end

  tools do
    tool :counting do
      implementation(Lagrange.Engine.Test.CountingTool)
    end
  end

  pipeline do
    stage(:t1, next: {:role, :t2}, executor: {:tool, :counting})
    stage(:t2, next: {:role, :t3}, executor: {:tool, :counting})
    stage(:t3, next: {:role, :t4}, executor: {:tool, :counting})
    stage(:t4, next: {:role, :t5}, executor: {:tool, :counting})
    stage(:t5, next: :complete, executor: {:tool, :counting})
  end

  routes do
    route(:tool_five, start: :t1)
  end
end
