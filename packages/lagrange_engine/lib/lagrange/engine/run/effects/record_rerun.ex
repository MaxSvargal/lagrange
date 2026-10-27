defmodule Lagrange.Engine.Run.Effects.RecordRerun do
  @moduledoc """
  The `:record_rerun` effect (`platform/FR-021`, `agents/FR-291`): records
  `rerun_after_end` against the thread's previous run when the person
  started this one within ten minutes of its ending.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Walls

  @doc "Whether `run` belongs to a thread a previous run can have ended on."
  @spec on_thread?(Run.t()) :: boolean()
  def on_thread?(%Run{thread_id: thread_id}), do: not is_nil(thread_id)

  @impl true
  def run(%{"id" => run_id}, _context) do
    with {:ok, run} <- Ash.get(Run, run_id, authorize?: false) do
      Walls.rerun_after_end(run)
    end
  end
end
