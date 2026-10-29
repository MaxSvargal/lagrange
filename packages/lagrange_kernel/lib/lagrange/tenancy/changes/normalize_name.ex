defmodule Lagrange.Tenancy.Changes.NormalizeName do
  @moduledoc """
  Stores the trimmed name `Lagrange.Tenancy.TenantName.validate/1` accepted, so
  one founder's `"  acme  "` and `"acme"` cannot both pass `unique_name`.

  Runs only when `:name` changes. A refused name is left as submitted for
  `Lagrange.Tenancy.Validations.NameIsWellFormed` to reject.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Tenancy.TenantName

  @impl true
  def change(changeset, _opts, _context) do
    if Ash.Changeset.changing_attribute?(changeset, :name) do
      normalize(changeset)
    else
      changeset
    end
  end

  defp normalize(changeset) do
    case TenantName.validate(Ash.Changeset.get_attribute(changeset, :name)) do
      {:ok, accepted} -> Ash.Changeset.force_change_attribute(changeset, :name, accepted)
      {:error, _reason} -> changeset
    end
  end
end
