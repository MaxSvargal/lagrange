defmodule Lagrange.Billing.Changes.Convert do
  @moduledoc """
  Marks a provider-owned subscription converted (`billing/FR-021`); a row
  already converted keeps what it has.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    if is_nil(changeset.data.converted_at) do
      Ash.Changeset.force_change_attribute(changeset, :converted_at, DateTime.utc_now())
    else
      Enum.reduce(
        [:method_ref, :currency, :current_period_start, :current_period_end],
        changeset,
        &Ash.Changeset.clear_change(&2, &1)
      )
    end
  end
end
