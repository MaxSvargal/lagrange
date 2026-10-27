defmodule Lagrange.Engine.Changes.RecordArtifacts do
  @moduledoc """
  Records a finishing stage's artifacts (`engine/FR-401`, `agents/FR-439`):
  its durable types inside the finish transaction, failing the finish on a
  fault, and the rest after it commits, never failing it. A reused stage
  (`reused?: true`) records the engine's types only: its own are the reuse
  rows `Lagrange.Engine.Reuse` writes. The stage's products are the ones it
  recorded, with the ones the finish is given in their place.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Artifacts
  alias Lagrange.Engine.StageProducts

  @impl Ash.Resource.Change
  def change(changeset, opts, _context) do
    reused? = Keyword.get(opts, :reused?, false)
    given = StageProducts.given(changeset.arguments)

    changeset
    |> Ash.Changeset.after_action(fn changeset, stage ->
      prior =
        case StageProducts.known(changeset.data, false) do
          :unknown -> StageProducts.all(changeset.data)
          known -> known
        end

      stage = StageProducts.put(stage, prior, given)

      with {:ok, run} <- run(stage),
           :ok <- finished(run, source(stage), reused?) do
        {:ok, stage}
      else
        {:error, reason} ->
          {:error,
           Ash.Error.Changes.InvalidChanges.exception(
             fields: [:output],
             message: "a durable artifact was not recorded: #{inspect(reason)}"
           )}
      end
    end)
    |> produced(reused?)
  end

  defp produced(changeset, true), do: changeset

  defp produced(changeset, false) do
    Ash.Changeset.after_transaction(changeset, fn
      _changeset, {:ok, %{outcome: :ok} = stage} = result ->
        with {:ok, run} <- run(stage), do: Artifacts.record_produced(run, source(stage), nil)
        result

      _changeset, result ->
        result
    end)
  end

  defp finished(run, stage, false), do: Artifacts.record_finished(run, stage)
  defp finished(run, stage, true), do: Artifacts.record_engine(run, stage)

  defp source(stage), do: Map.merge(stage, StageProducts.all(stage))

  defp run(stage), do: Ash.get(Lagrange.Engine.Run, stage.run_id, authorize?: false)
end
