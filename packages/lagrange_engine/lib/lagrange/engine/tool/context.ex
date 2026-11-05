defmodule Lagrange.Engine.Tool.Context do
  @moduledoc """
  What a tool is told about the call it serves (`agents/FR-415`): ids and a
  deadline, never a run or stage struct, so a tool cannot read model-stage
  state.
  """
  @moduledoc tier: :public

  @enforce_keys [:run_id]
  defstruct [:run_id, :stage_id, :tenant_id, :scope, :deadline]

  @type t :: %__MODULE__{
          run_id: String.t(),
          stage_id: String.t() | nil,
          tenant_id: String.t() | nil,
          scope: term(),
          deadline: integer() | nil
        }
end
