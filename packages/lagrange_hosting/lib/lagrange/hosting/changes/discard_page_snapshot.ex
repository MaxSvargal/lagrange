defmodule Lagrange.Hosting.Changes.DiscardPageSnapshot do
  @moduledoc """
  Discards the environment's page snapshot when a deployment goes live, in the
  same transaction (`sandbox/FR-330/S4`).
  """
  use Ash.Resource.Change

  alias Lagrange.Hosting.Routing.PageSnapshot

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, deployment ->
      if deployment.state == :live,
        do: PageSnapshot.discard(to_string(deployment.environment_ref))

      {:ok, deployment}
    end)
  end
end
