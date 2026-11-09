defmodule Lagrange.Loop.Store do
  @moduledoc """
  The loop's rows: a loop per `mix lagrange.loop run`, a run per task
  (`coding-loop/FR-002`), the run events `log` prints (`coding-loop/FR-006`),
  the holds on starts (`coding-loop/FR-011`) and the inbox
  (`coding-loop/FR-037`).
  """
  @moduledoc tier: :internal
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Loop.Store.Loop)
    resource(Lagrange.Loop.Store.TaskRun)
    resource(Lagrange.Loop.Store.Event)
    resource(Lagrange.Loop.Store.Hold)
    resource(Lagrange.Loop.Store.Item)
    resource(Lagrange.Loop.Store.Setting)
  end
end
