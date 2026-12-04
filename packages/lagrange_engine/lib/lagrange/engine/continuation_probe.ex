defmodule Lagrange.Engine.ContinuationProbe do
  @moduledoc """
  Answers whether a run's application is down, so the engine settles a stage
  out of room instead of continuing it against an app that cannot answer
  (`agents/FR-1950`). Configured as `continuation_probe:` under
  `Lagrange.Engine.Pipeline`.
  """
  @moduledoc tier: :public

  @callback app_down?(run :: term()) :: boolean()
end
