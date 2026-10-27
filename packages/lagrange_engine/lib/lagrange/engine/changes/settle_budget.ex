defmodule Lagrange.Engine.Changes.SettleBudget do
  @moduledoc """
  Settles an admitted run's budget once (`agents/FR-424`): its first stage's
  profile value, clamped by its plan's cap, else the shipped default. A
  budget the caller names is kept only below that figure, so a caller can
  narrow a run and never widen it.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      settled = settled(changeset)

      budget =
        case Ash.Changeset.get_argument(changeset, :budget_usd) do
          %Decimal{} = asked -> Decimal.min(asked, settled)
          _unasked -> settled
        end

      Ash.Changeset.force_change_attribute(changeset, :budget_usd, budget)
    end)
  end

  defp settled(changeset) do
    get = &Ash.Changeset.get_attribute(changeset, &1)
    subject = subject(get.(:starting_stage))
    context = Loader.context(%{tenant_id: get.(:tenant_id), route: get.(:route)}, subject)
    Profiles.run_budget(subject, context)
  end

  defp subject(nil), do: "planner"
  defp subject(role), do: to_string(role)
end
