defmodule Ops.Gates.SourceRules.StageKills do
  @moduledoc "A test kills only the stage processes it started (`testing/FR-040`)."

  import Ops.Gates.SourceRules

  @tests [
    "apps/*/test/**/*.ex",
    "apps/*/test/**/*.exs",
    "packages/*/test/**/*.ex",
    "packages/*/test/**/*.exs"
  ]

  def rules do
    [
      forbids(
        "stage_kills_scoped",
        @tests,
        ast(&wholesale_kill?/1),
        "kills every stage process on the node, including other async tests'; capture `stage_owner = self()` in the test and call Axonn.Engine.Test.stop_started_by(stage_owner) from on_exit"
      )
    ]
  end

  defp wholesale_kill?({:for, _, args}),
    do: contains?(args, &processes?/1) and contains?(args, &kill?/1)

  defp wholesale_kill?(_node), do: false

  defp processes?(
         {{:., _, [{:__aliases__, _, [:Axonn, :Engine, :StageRunner]}, :processes]}, _, []}
       ),
       do: true

  defp processes?({{:., _, [{:__aliases__, _, [:StageRunner]}, :processes]}, _, []}), do: true
  defp processes?(_node), do: false

  defp kill?({{:., _, [{:__aliases__, _, [:Process]}, :exit]}, _, [_pid, :kill]}), do: true
  defp kill?(_node), do: false

  defp contains?(ast, pred) do
    {_, found} = Macro.prewalk(ast, false, fn node, acc -> {node, acc or pred.(node)} end)
    found
  end
end
