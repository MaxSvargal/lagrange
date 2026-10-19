defmodule Ops.Gates.SourceRules.EngineClock do
  @moduledoc "The engine's run path reads the time only through `Axonn.Engine.Clock` (`testing/FR-041`)."

  import Ops.Gates.SourceRules

  @sources [
    "packages/axonn_engine/lib/**/*.ex",
    "apps/axonn/lib/axonn/engine/**/*.ex",
    "apps/axonn/lib/axonn/build/**/*.ex"
  ]
  @clock "packages/axonn_engine/lib/axonn/engine/clock.ex"
  @calls [{:DateTime, :utc_now}, {:NaiveDateTime, :utc_now}, {:System, :system_time}, {:System, :os_time}]

  def rules do
    [
      only_in(
        "engine_clock",
        @sources,
        ast(&wall_clock?/1),
        [@clock],
        "reads the wall clock on the engine's run path, so a bound fake clock never reaches it; call Engine.Clock.now/0 (Axonn.Engine.now/0 outside the engine)"
      )
    ]
  end

  defp wall_clock?({{:., _, [{:__aliases__, _, [module]}, function]}, _, _args}),
    do: {module, function} in @calls

  defp wall_clock?(_node), do: false
end
