defmodule Lagrange.Product.Transformers.Check do
  @moduledoc """
  Runs the declaration's own checks while a product compiles, so a
  duplicate, a platform-owned name or an unknown unit fails its compilation
  (`platform/FR-035/S2`). Named modules are checked after compilation.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Product.Verifiers

  @checks [Verifiers.Unique, Verifiers.PlatformOwned, Verifiers.Units]

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    case Enum.flat_map(@checks, &errors(&1, dsl)) do
      [] -> {:ok, dsl}
      [error | _rest] -> {:error, error}
    end
  end

  defp errors(check, dsl) do
    case check.verify(dsl) do
      :ok -> []
      {:error, errors} -> errors
    end
  end
end
