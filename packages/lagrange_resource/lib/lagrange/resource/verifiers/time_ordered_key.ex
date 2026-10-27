defmodule Lagrange.Resource.Verifiers.TimeOrderedKey do
  @moduledoc """
  Fails the build when a table's UUID primary key defaults to a random UUID
  (`testing/FR-084`), so a new row lands at its index's right edge. A key
  marked `sensitive?: true` is a bearer capability and stays random, so it
  does not carry its mint time.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    if Verifier.get_persisted(dsl, :data_layer) == AshPostgres.DataLayer do
      dsl
      |> Ash.Resource.Info.attributes()
      |> Enum.find(&(&1.primary_key? and &1.type == Ash.Type.UUID and &1.default != nil))
      |> case do
        %{sensitive?: false, name: name} -> {:error, error(dsl, name)}
        _ -> :ok
      end
    else
      :ok
    end
  end

  defp error(dsl, name) do
    DslError.exception(
      module: Verifier.get_persisted(dsl, :module),
      path: [:attributes, name],
      message:
        "primary key #{inspect(name)} defaults to a random UUID; declare it `uuid_v7_primary_key #{inspect(name)}`, or mark it `sensitive?: true` when the key is a bearer capability"
    )
  end
end
