defmodule Lagrange.Engine.Run.Changes.SettleFlow do
  @moduledoc """
  Fills what a flow run's admission leaves out (`agents/FR-464`): its route is
  the one its flow declares under the flow's own name, and its instruction is
  that name.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Pipelines

  @impl true
  def change(changeset, _opts, _context) do
    pipeline = Pipelines.name(Ash.Changeset.get_attribute(changeset, :pipeline))

    changeset
    |> default(:route, pipeline)
    |> default(:instruction, to_string(pipeline))
  end

  defp default(changeset, field, value) do
    if is_nil(Ash.Changeset.get_attribute(changeset, field)),
      do: Ash.Changeset.force_change_attribute(changeset, field, value),
      else: changeset
  end
end
