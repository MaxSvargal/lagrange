defmodule Lagrange.Engine.Run.Changes.PinSettings do
  @moduledoc """
  Pins a flow run's settings at admission (`engine/FR-553`): the flow's code
  defaults under its tenant's current row, read in the admission's
  transaction and stored with that row's version, `nil` when only code
  defaults apply. A caller cannot pass them.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Flow.Settings

  @impl true
  def change(changeset, _opts, _context), do: Ash.Changeset.before_action(changeset, &pin/1)

  defp pin(changeset) do
    with {:ok, flow} <-
           Lagrange.Engine.Pipelines.fetch(Ash.Changeset.get_attribute(changeset, :pipeline)),
         tenant_id when not is_nil(tenant_id) <-
           Ash.Changeset.get_attribute(changeset, :tenant_id) do
      {values, version} = Settings.resolve(flow, tenant_id)

      changeset
      |> Ash.Changeset.force_change_attribute(:settings, Settings.dump(flow, values))
      |> Ash.Changeset.force_change_attribute(:settings_version, version)
    else
      _unpinned -> changeset
    end
  end
end
