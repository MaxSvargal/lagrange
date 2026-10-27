defmodule Lagrange.Engine.Changes.RecordStageProducts do
  @moduledoc """
  Records the products a stage action is given -- `output`, `plan`,
  `self_check_detail`, `size` -- as the stage's engine artifacts, inside the
  write's transaction, failing it on a fault (`engine/FR-436`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Artifacts
  alias Lagrange.Engine.StageProducts

  @impl Ash.Resource.Change
  def change(changeset, _opts, _context) do
    given = StageProducts.given(changeset.arguments)
    prior = StageProducts.known(changeset.data, changeset.action_type == :create)

    Ash.Changeset.after_action(changeset, fn _changeset, stage ->
      with :ok <- record(stage, given) do
        {:ok, StageProducts.put(stage, prior, given)}
      end
    end)
  end

  defp record(_stage, given) when given == %{}, do: :ok

  defp record(stage, given) do
    source = Map.merge(stage, given)

    with {:ok, run} <- Ash.get(Lagrange.Engine.Run, stage.run_id, authorize?: false) do
      Enum.reduce_while(given, :ok, fn {field, _value}, :ok ->
        case Artifacts.record_durable(run, source, StageProducts.type(field)) do
          {:ok, _artifact} -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, failed(field, reason)}}
        end
      end)
    end
  end

  defp failed(field, reason) do
    Ash.Error.Changes.InvalidChanges.exception(
      fields: [field],
      message: "the stage's #{field} was not recorded: #{inspect(reason)}"
    )
  end
end
