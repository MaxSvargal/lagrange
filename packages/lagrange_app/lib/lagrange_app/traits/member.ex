defmodule LagrangeApp.Traits.Member do
  @moduledoc "Refuses an assignee who is not a member of the row's organization (`design/FR-374`)."

  use Ash.Resource.Change

  @refused "is not a member of this organization"

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def change(changeset, opts, _context) do
    field = Keyword.fetch!(opts, :field)

    with true <- Ash.Changeset.changing_attribute?(changeset, field),
         assignee when not is_nil(assignee) <- Ash.Changeset.get_attribute(changeset, field),
         false <- member?(opts[:teams], assignee, changeset.tenant) do
      Ash.Changeset.add_error(changeset, field: field, message: @refused)
    else
      _member_or_unchanged -> changeset
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp member?(teams, assignee, organization) when is_binary(organization),
    do: teams.role(to_string(assignee), organization) != nil

  defp member?(_teams, _assignee, _organization), do: false
end
