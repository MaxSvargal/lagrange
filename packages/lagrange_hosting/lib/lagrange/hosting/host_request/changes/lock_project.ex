defmodule Lagrange.Hosting.HostRequest.Changes.LockProject do
  @moduledoc """
  Takes the project's advisory lock (`Lagrange.Hosting.AdvisoryLock.with_project/2`)
  before a decision writes, the lock `Changes.Record` holds, so a sighting
  never writes over a decision made after it read the row.
  """
  use Ash.Resource.Change

  alias Lagrange.Hosting.AdvisoryLock

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      project_ref =
        Ash.Changeset.get_attribute(changeset, :project_ref) || changeset.data.project_ref

      AdvisoryLock.with_project(project_ref, fn -> changeset end)
    end)
  end
end
