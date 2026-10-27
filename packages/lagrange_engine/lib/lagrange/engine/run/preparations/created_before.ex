defmodule Lagrange.Engine.Run.Preparations.CreatedBefore do
  @moduledoc """
  Narrows a read to the runs created before the time in the `argument:`
  option, as an id range on the primary key (`engine/FR-435`).
  """
  @moduledoc tier: :internal

  use Ash.Resource.Preparation

  require Ash.Query

  alias Lagrange.Engine.Ids

  @impl true
  def prepare(query, opts, _context) do
    before = Ash.Query.get_argument(query, Keyword.fetch!(opts, :argument))
    floor = Ids.floor(before)
    Ash.Query.filter(query, id < ^floor)
  end
end
