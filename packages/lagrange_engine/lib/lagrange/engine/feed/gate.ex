defmodule Lagrange.Engine.Feed.Gate do
  @moduledoc """
  The gate open on a run as `Lagrange.Engine.Feed` holds it (`agents/FR-460`).
  `ask` is nil when the gate carries no question; a reader draws the gate by
  its kind then.
  """
  @moduledoc tier: :internal

  defstruct [:id, :kind, :stage_id, :ask]

  @type t :: %__MODULE__{
          id: String.t() | nil,
          kind: atom() | String.t() | nil,
          stage_id: String.t() | nil,
          ask: term()
        }
end
