defmodule Lagrange.Tenancy.Changes.DerivePlan do
  @moduledoc """
  Sets `plan`: the operator's override, else the plan a lifecycle participant
  gives (Billing's live subscription), else it stays as it is
  (`tenancy/FR-010`).

  With billing off and no override, or for the house tenant, the plan stays as
  it is, so turning billing off downgrades nobody. Runs before the action so
  the `plan_changed` step sees the derived plan.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Ash.Changeset
  alias Lagrange.Tenancy.Lifecycle

  @impl true
  def change(changeset, _opts, _context) do
    Changeset.before_action(changeset, fn changeset ->
      case derive(changeset) do
        nil -> changeset
        plan -> Changeset.force_change_attribute(changeset, :plan, plan)
      end
    end)
  end

  defp derive(%{data: %{house?: true}}), do: nil

  defp derive(changeset) do
    case Changeset.get_attribute(changeset, :plan_override) do
      nil -> lifecycle_plan(changeset.data)
      override -> override
    end
  end

  defp lifecycle_plan(tenant) do
    case Lifecycle.plan(tenant) do
      {:ok, plan} -> plan
      :none -> nil
    end
  end
end
