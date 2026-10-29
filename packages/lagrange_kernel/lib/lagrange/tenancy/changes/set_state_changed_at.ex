defmodule Lagrange.Tenancy.Changes.SetStateChangedAt do
  @moduledoc """
  Stamps `state_changed_at` on every lifecycle transition.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.force_change_attribute(changeset, :state_changed_at, DateTime.utc_now())
  end

  @impl true
  def atomic(_changeset, _opts, _context) do
    {:atomic, %{state_changed_at: Ash.Expr.expr(fragment("now()"))}}
  end
end
