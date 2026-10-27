defmodule Lagrange.Engine.Changes.ReserveEnvironment do
  @moduledoc """
  Records the environment and sandbox an admission names on the run's
  hosting attachment as a reservation, in the admission's transaction
  (`engine/FR-435`): the run keeps them while it waits to start, without
  holding the environment.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Changes.HoldEnvironment
  alias Lagrange.Engine.Workspace

  @impl true
  def change(changeset, _opts, _context) do
    facts = %{
      environment_id: Ash.Changeset.get_argument(changeset, :environment_id),
      sandbox_ref: Ash.Changeset.get_argument(changeset, :sandbox_ref),
      provisioned?: Ash.Changeset.get_argument(changeset, :sandbox_provisioned_by_run?) == true
    }

    Ash.Changeset.after_action(changeset, fn _changeset, run -> reserve(run, facts) end)
  end

  defp reserve(run, %{environment_id: nil, sandbox_ref: nil}), do: {:ok, run}

  defp reserve(run, facts) do
    case Workspace.reserve_holder(run.id, facts, HoldEnvironment.holder_opts(run)) do
      {:ok, _reservation} -> {:ok, run}
      {:error, error} -> {:error, error}
    end
  end
end
