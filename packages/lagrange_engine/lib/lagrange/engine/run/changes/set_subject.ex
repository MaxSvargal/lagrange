defmodule Lagrange.Engine.Run.Changes.SetSubject do
  @moduledoc """
  Stores the `subject` argument of `:admit_flow`, `{resource, primary_key}`,
  as the run's `subject_resource` and `subject_id` (`engine/FR-557`). A run
  admitted with no subject stores neither.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl Ash.Resource.Change
  def change(changeset, _opts, _context) do
    case Ash.Changeset.get_argument(changeset, :subject) do
      nil ->
        changeset

      {resource, id} when is_atom(resource) and not is_nil(id) ->
        changeset
        |> Ash.Changeset.force_change_attribute(:subject_resource, inspect(resource))
        |> Ash.Changeset.force_change_attribute(:subject_id, to_string(id))

      other ->
        Ash.Changeset.add_error(changeset,
          field: :subject,
          message: "is not {resource, primary_key}: %{subject}",
          vars: [subject: inspect(other)]
        )
    end
  end
end
