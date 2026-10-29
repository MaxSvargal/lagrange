defmodule Lagrange.Hosting.ApplicationSecret.Changes.OwnFromProject do
  @moduledoc """
  Copies `owner_ref` off the project `project_ref` names, so the owner check
  compares the project's owner with the actor's rather than trusting a value
  the caller supplied.

  ⚠️ Read with `authorize?: false` on purpose: the question is whose project
  this is, not whether the actor may see it.

  Asked as the actor, a foreigner would get "not found" and the row's own
  owner check would refuse. That refusal names the project, not the secret:
  the same words a missing project gets, so a foreigner learns nothing.
  """
  use Ash.Resource.Change

  alias Lagrange.Hosting.Project

  @impl true
  def change(changeset, _opts, _context) do
    project_ref = Ash.Changeset.get_argument(changeset, :project_ref)

    case project_ref && Ash.get(Project, project_ref, authorize?: false) do
      {:ok, %Project{owner_ref: owner_ref}} ->
        Ash.Changeset.force_change_attribute(changeset, :owner_ref, owner_ref)

      _missing ->
        Ash.Changeset.add_error(changeset, field: :project_ref, message: "no such project")
    end
  end
end
