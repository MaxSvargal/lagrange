defmodule Lagrange.Engine.Feed.Stage do
  @moduledoc "One stage of a run as `Lagrange.Engine.Feed` holds it (`agents/FR-460`)."
  @moduledoc tier: :internal

  defstruct [:id, :role, :attempt, :outcome, status: :running]

  @type t :: %__MODULE__{
          id: String.t() | nil,
          role: atom() | String.t() | nil,
          attempt: pos_integer() | nil,
          status: :running | :finished,
          outcome: atom() | String.t() | nil
        }
end
