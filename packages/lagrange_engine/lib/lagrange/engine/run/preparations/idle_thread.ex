defmodule Lagrange.Engine.Run.Preparations.IdleThread do
  @moduledoc """
  Narrows a read to the runs whose thread has no other run going, created or
  ended since `idle_since` (`engine/FR-435`); a creation time is an id range.
  """
  @moduledoc tier: :internal

  use Ash.Resource.Preparation

  require Ash.Query

  alias Lagrange.Engine.Ids

  @impl true
  def prepare(query, opts, _context) do
    since = Ash.Query.get_argument(query, :idle_since)
    floor = Ids.floor(since)
    terminal = Keyword.fetch!(opts, :terminal_states)

    Ash.Query.filter(
      query,
      not exists(
        thread.runs,
        state not in ^terminal or id >= ^floor or terminated_at >= ^since
      )
    )
  end
end
