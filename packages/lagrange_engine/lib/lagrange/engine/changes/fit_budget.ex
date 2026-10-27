defmodule Lagrange.Engine.Changes.FitBudget do
  @moduledoc """
  Holds a reservation to the run's budget (`metering/FR-034`): the fit is
  the update's own expression, so a reservation that does not fit with
  those already held writes nothing and fails as stale.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Expr

  @impl true
  def change(changeset, _opts, _context), do: fit(changeset)

  @impl true
  def atomic(changeset, _opts, _context), do: {:ok, fit(changeset)}

  defp fit(changeset) do
    amount = Ash.Changeset.get_argument(changeset, :amount_usd)

    Ash.Changeset.atomic_update(
      changeset,
      :reserved_usd,
      Ash.Expr.expr(
        if reserved_usd + spent_usd + ^amount <= budget_usd do
          reserved_usd + ^amount
        else
          error(Ash.Error.Changes.StaleRecord, %{resource: "Lagrange.Engine.Run", filter: %{}})
        end
      )
    )
  end
end
