defmodule Lagrange.Engine.Evals.Experiments.Draft do
  @moduledoc "Refuses an arm for an experiment that is no longer a draft (`agents/FR-283`)."
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    with id when not is_nil(id) <- Ash.Changeset.get_attribute(changeset, :experiment_id),
         {:ok, %{status: status, key: key}} when status != :draft <-
           Ash.get(Lagrange.Engine.Evals.Experiment, id, authorize?: false) do
      {:error,
       field: :experiment_id, message: "experiment #{key} has started; its arms are fixed"}
    else
      _draft_or_unknown -> :ok
    end
  end
end
