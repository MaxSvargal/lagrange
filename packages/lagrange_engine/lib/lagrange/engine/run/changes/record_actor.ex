defmodule Lagrange.Engine.Run.Changes.RecordActor do
  @moduledoc """
  Writes the person a run acts for into `scope_snapshot["actor"]`
  (`engine/FR-554`): what `AshOban.store_actor/3` stores for the action's
  actor, with the run's tenant added. A snapshot naming `"platform"` keeps
  it. An actor the persister does not store leaves no reference, and a
  reference the caller wrote itself is dropped, so a caller cannot admit a
  run for someone else; only the engine's own admission (`authorize?:
  false`) keeps the snapshot it is handed.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, context) do
    snapshot = Ash.Changeset.get_attribute(changeset, :scope_snapshot) || %{}
    tenant_id = Ash.Changeset.get_attribute(changeset, :tenant_id)

    case {snapshot["actor"], reference(context.actor, tenant_id), context.authorize?} do
      {"platform", _stored, _authorize?} -> changeset
      {_given, nil, false} -> changeset
      {nil, nil, _authorize?} -> changeset
      {_given, stored, _authorize?} -> put(changeset, snapshot, stored)
    end
  end

  defp put(changeset, snapshot, nil),
    do:
      Ash.Changeset.force_change_attribute(
        changeset,
        :scope_snapshot,
        Map.delete(snapshot, "actor")
      )

  defp put(changeset, snapshot, stored),
    do:
      Ash.Changeset.force_change_attribute(
        changeset,
        :scope_snapshot,
        Map.put(snapshot, "actor", stored)
      )

  @doc """
  The stored reference of `actor` in `tenant_id`: the persister's map with the
  tenant added, or `nil` for an actor it does not store.
  """
  @spec reference(term(), Ash.UUID.t() | nil) :: map() | nil
  def reference(actor, tenant_id) do
    case AshOban.store_actor(%{}, actor) do
      %{"actor" => %{} = stored} -> Map.put(stored, "tenant_id", tenant_id)
      _none -> nil
    end
  end
end
