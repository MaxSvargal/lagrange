defmodule Lagrange.Engine.Changes.ResolveAddressee do
  @moduledoc """
  Writes a sentence's addressee as its kind and opaque reference
  (`engine/FR-437`), from the `addressee` argument or from the
  `variant_id` and `environment_id` a caller supplied, and fills the
  tenant from the thread when the caller gave none.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> from_argument(Ash.Changeset.get_argument(changeset, :addressee))
    |> reference()
    |> stamp_tenant()
  end

  defp from_argument(changeset, nil), do: changeset

  defp from_argument(changeset, kind) when is_atom(kind),
    do: Ash.Changeset.change_attribute(changeset, :addressee_kind, kind)

  defp from_argument(changeset, {kind, ref}) when is_atom(kind) do
    changeset
    |> Ash.Changeset.change_attribute(:addressee_kind, kind)
    |> Ash.Changeset.change_attribute(:addressee_ref, ref)
  end

  defp from_argument(changeset, {kind, run_id, ref}) when is_atom(kind) do
    changeset
    |> from_argument({kind, ref})
    |> Ash.Changeset.change_attribute(:run_id, run_id)
  end

  defp from_argument(changeset, addressee) do
    Ash.Changeset.add_error(changeset,
      field: :addressee,
      message: "#{inspect(addressee)} is not an addressee with a reference"
    )
  end

  defp reference(changeset) do
    case Ash.Changeset.get_attribute(changeset, :addressee_ref) do
      nil ->
        ref =
          Ash.Changeset.get_argument(changeset, :variant_id) ||
            Ash.Changeset.get_argument(changeset, :environment_id)

        Ash.Changeset.change_attribute(changeset, :addressee_ref, ref)

      _given ->
        changeset
    end
  end

  defp stamp_tenant(changeset) do
    with nil <- Ash.Changeset.get_attribute(changeset, :tenant_id),
         thread_id when is_binary(thread_id) <- Ash.Changeset.get_attribute(changeset, :thread_id),
         {:ok, thread} <- Ash.get(Lagrange.Engine.Thread, thread_id, authorize?: false) do
      Ash.Changeset.force_change_attribute(changeset, :tenant_id, thread.tenant_id)
    else
      _known_or_missing -> changeset
    end
  end
end
