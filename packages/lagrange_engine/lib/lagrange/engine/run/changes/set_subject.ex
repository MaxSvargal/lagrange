defmodule Lagrange.Engine.Run.Changes.SetSubject do
  @moduledoc """
  Stores the `subject` argument of `:admit_flow`, `{resource, primary_key}`,
  as the run's `subject_resource` and `subject_id`, once the caller's scope
  has read the record; a record it cannot read refuses admission naming the
  subject (`engine/FR-557`). A run admitted with no subject stores neither.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl Ash.Resource.Change
  def change(changeset, _opts, context) do
    case Ash.Changeset.get_argument(changeset, :subject) do
      nil ->
        changeset

      {resource, id} when is_atom(resource) and not is_nil(id) ->
        if readable?(changeset, context, resource, id) do
          changeset
          |> Ash.Changeset.force_change_attribute(:subject_resource, inspect(resource))
          |> Ash.Changeset.force_change_attribute(:subject_id, to_string(id))
        else
          refuse(changeset, "cannot be read in this scope: #{inspect(resource)} #{id}")
        end

      other ->
        refuse(changeset, "is not {resource, primary_key}: #{inspect(other)}")
    end
  end

  # Read once, as the caller: the tenant's context the run's own policies
  # read, and the caller's choice to authorize.
  defp readable?(changeset, context, resource, id) do
    Ash.Resource.Info.resource?(resource) and
      match?(
        {:ok, %{}},
        Ash.get(resource, id,
          actor: context.actor,
          tenant: changeset.tenant,
          context: Map.take(changeset.context, [:tenant_id]),
          authorize?: context.authorize? != false,
          not_found_error?: false
        )
      )
  rescue
    _unreadable -> false
  end

  defp refuse(changeset, message),
    do: Ash.Changeset.add_error(changeset, field: :subject, message: message)
end
