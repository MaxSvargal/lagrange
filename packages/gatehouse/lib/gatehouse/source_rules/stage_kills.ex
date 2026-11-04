defmodule Gatehouse.SourceRules.StageKills do
  @moduledoc """
  A test kills only the stage processes it started (`testing/FR-040`,
  `testing/FR-068`). `source_rules:` in `.gatehouse.exs` names the `tests:`
  globs scanned and `stages: [runner:, supervisor:, stop:]`: the module whose
  `processes/0` lists every stage, the stage supervisor, and the call a test
  makes instead; without `stages:` the rule checks nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @impl true
  def rules, do: rules(config())

  @doc "The rules over the `source_rules:` section `config`."
  def rules(config) do
    case config[:stages] do
      nil ->
        []

      stages ->
        runner = Module.split(stages[:runner])
        supervisor = stages[:supervisor] |> Module.split() |> List.last()

        [
          forbids(
            "stage_kills_scoped",
            Keyword.get(config, :tests, []),
            ast(&wholesale_kill?(&1, runner, supervisor)),
            "kills every stage process on the node, including other async tests'; capture `stage_owner = self()` in the test and call #{stages[:stop]}(stage_owner) from on_exit"
          )
        ]
    end
  end

  defp wholesale_kill?({:for, _, args}, runner, supervisor),
    do: every_stage_killed?(args, runner, supervisor)

  defp wholesale_kill?({{:., _, [{:__aliases__, _, [:Enum]}, fun]}, _, args}, runner, supervisor)
       when fun in [:each, :map],
       do: every_stage_killed?(args, runner, supervisor)

  defp wholesale_kill?(_node, _runner, _supervisor), do: false

  defp every_stage_killed?(args, runner, supervisor),
    do: contains?(args, &every_stage?(&1, runner, supervisor)) and contains?(args, &kill?/1)

  defp every_stage?(
         {{:., _, [{:__aliases__, _, parts}, :processes]}, _, []},
         runner,
         _supervisor
       ),
       do: segments(parts) in [runner, [List.last(runner)]]

  defp every_stage?(
         {{:., _, [{:__aliases__, _, [:Task, :Supervisor]}, :children]}, _, [name]},
         _runner,
         supervisor
       ),
       do: stage_supervisor?(name, supervisor)

  defp every_stage?(_node, _runner, _supervisor), do: false

  defp stage_supervisor?({:__aliases__, _, parts}, supervisor), do: supervisor in segments(parts)

  defp stage_supervisor?(other, supervisor),
    do: contains?(other, &stage_supervisor_name?(&1, supervisor))

  defp stage_supervisor_name?({:__aliases__, _, parts}, supervisor),
    do: supervisor in segments(parts)

  defp stage_supervisor_name?({{:., _, [_, :supervisor]}, _, _args}, _supervisor), do: true
  defp stage_supervisor_name?(_node, _supervisor), do: false

  defp segments(parts), do: Enum.map(parts, &if(is_atom(&1), do: Atom.to_string(&1)))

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
