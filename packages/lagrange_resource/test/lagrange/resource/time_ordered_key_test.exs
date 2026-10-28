defmodule Lagrange.Resource.TimeOrderedKeyTest do
  @moduledoc """
  `testing/FR-084`: a table's UUID primary key is UUIDv7 unless it is a
  bearer capability marked `sensitive?: true`, or the resource does not
  compile.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.Compile

  @tag subject: ["testing/FR-084/S1", "Lagrange.Resource/no-resource-mints-random-uuid"]
  test "a random UUID primary key fails the build naming the module, the path and the fix" do
    module = Compile.unique(__MODULE__)

    assert {:error, %Spark.Error.DslError{} = error} =
             Compile.compile(fixture(module, "uuid_primary_key(:id)"), module)

    message = Exception.message(error)
    assert message =~ inspect(module)
    assert message =~ "attributes -> id"
    assert message =~ "uuid_v7_primary_key :id"
  end

  @tag subject: "testing/FR-084/S2"
  test "a UUIDv7 key and a sensitive random key compile" do
    for key <- ["uuid_v7_primary_key(:id)", "uuid_primary_key(:id, sensitive?: true)"] do
      module = Compile.unique(__MODULE__)
      assert {:ok, ^module} = Compile.compile(fixture(module, key), module)
    end
  end

  defp fixture(module, key) do
    """
    defmodule #{inspect(module)} do
      use Ash.Resource,
        domain: nil,
        data_layer: AshPostgres.DataLayer,
        extensions: [Lagrange.Resource]

      postgres do
        table("time_ordered_key_fixtures")
        repo(Lagrange.Resource.TestRepo)
      end

      attributes do
        #{key}
      end

      actions do
        defaults([:read])
      end
    end
    """
  end
end
