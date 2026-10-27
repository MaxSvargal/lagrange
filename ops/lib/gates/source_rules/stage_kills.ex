defmodule Ops.Gates.SourceRules.StageKills do
  @moduledoc "A test kills only the stage processes it started (`testing/FR-040`, `testing/FR-068`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @tests [
    "apps/*/test/**/*.ex",
    "apps/*/test/**/*.exs",
    "packages/*/test/**/*.ex",
    "packages/*/test/**/*.exs"
  ]

  @impl true
  def rules do
    [
      forbids(
        "stage_kills_scoped",
        @tests,
        ast(&wholesale_kill?/1),
        "kills every stage process on the node, including other async tests'; capture `stage_owner = self()` in the test and call Lagrange.Engine.Test.stop_started_by(stage_owner) from on_exit"
      )
    ]
  end

  defp wholesale_kill?({:for, _, args}), do: every_stage_killed?(args)

  defp wholesale_kill?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, args})
       when fun in [:each, :map],
       do: every_stage_killed?(args)

  defp wholesale_kill?(_node), do: false

  defp every_stage_killed?(args),
    do: contains?(args, &every_stage?/1) and contains?(args, &kill?/1)

  defp every_stage?(
         {{:., _, [{:__aliases__, _, [:Lagrange, :Engine, :StageRunner]}, :processes]}, _, []}
       ),
       do: true

  defp every_stage?({{:., _, [{:__aliases__, _, [:StageRunner]}, :processes]}, _, []}), do: true

  defp every_stage?(
         {{:., _, [{:__aliases__, _, [:Task, :Supervisor]}, :children]}, _, [supervisor]}
       ),
       do: stage_supervisor?(supervisor)

  defp every_stage?(_node), do: false

  defp stage_supervisor?({:__aliases__, _, parts}),
    do: Enum.any?(parts, &(&1 == :StageSupervisor))

  defp stage_supervisor?(other), do: contains?(other, &stage_supervisor_name?/1)

  defp stage_supervisor_name?({:__aliases__, _, parts}), do: :StageSupervisor in parts
  defp stage_supervisor_name?({{:., _, [_, :supervisor]}, _, _args}), do: true
  defp stage_supervisor_name?(_node), do: false

  defp kill?({{:., _, [{:__aliases__, _, [:Process]}, :exit]}, _, [_pid, _reason]}), do: true

  defp kill?({{:., _, [{:__aliases__, _, [:Task, :Supervisor]}, :terminate_child]}, _, _args}),
    do: true

  defp kill?({:&, _, [{:/, _, [{{:., _, [{:__aliases__, _, [:Process]}, :exit]}, _, _}, 2]}]}),
    do: true

  defp kill?(_node), do: false

  defp contains?(ast, pred) do
    {_, found} = Macro.prewalk(ast, false, fn node, acc -> {node, acc or pred.(node)} end)
    found
  end
end
