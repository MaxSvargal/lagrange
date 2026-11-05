defmodule Lagrange.Loop.Store do
  @moduledoc """
  The loop's rows: a loop per `mix lagrange.loop run`, a run per task
  (`coding-loop/FR-002`) and the run events `log` prints (`coding-loop/FR-006`).
  """
  @moduledoc tier: :internal
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Loop.Store.Loop)
    resource(Lagrange.Loop.Store.TaskRun)
    resource(Lagrange.Loop.Store.Event)
  end
end
