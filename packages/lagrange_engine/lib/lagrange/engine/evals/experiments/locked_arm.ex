defmodule Lagrange.Engine.Evals.Experiments.LockedArm do
  @moduledoc """
  Refuses a profile layer for an arm whose experiment is running or paused
  (`agents/FR-283/S4`): the arm's runs keep the settings locked at start.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Engine.Evals.Experiment
  alias Lagrange.Engine.Evals.ExperimentArm

  @impl true
  def change(changeset, _opts, _context) do
    with :arm <- Ash.Changeset.get_attribute(changeset, :scope_kind),
         {:ok, arm_id} <- Ecto.UUID.cast(Ash.Changeset.get_attribute(changeset, :scope_key) || ""),
         %ExperimentArm{key: arm, experiment: %Experiment{key: experiment, status: status}}
         when status in [:running, :paused] <- arm(arm_id) do
      Ash.Changeset.add_error(changeset,
        field: :scope_key,
        message:
          "arm #{arm} of experiment #{experiment} is locked while the experiment is #{status}"
      )
    else
      _unlocked -> changeset
    end
  end

  defp arm(id) do
    ExperimentArm
    |> Ash.Query.filter(id == ^id)
    |> Ash.Query.load(:experiment)
    |> Ash.read_one!(authorize?: false)
  end
end
