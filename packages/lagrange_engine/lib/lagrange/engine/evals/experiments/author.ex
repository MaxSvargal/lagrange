defmodule Lagrange.Engine.Evals.Experiments.Author do
  @moduledoc "Sets an experiment's `author_id` to the operator defining it (`agents/FR-283`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, %{actor: actor}) do
    if not Lagrange.Resource.operator?(actor) or
         Ash.Changeset.get_attribute(changeset, :author_id),
       do: changeset,
       else: Ash.Changeset.force_change_attribute(changeset, :author_id, actor.id)
  end

  def change(changeset, _opts, _context), do: changeset
end
