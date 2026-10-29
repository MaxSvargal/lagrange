defmodule Lagrange.Product.Verifiers.Extensions do
  @moduledoc "Each registered extension implements `Lagrange.Extension` and is registered once (`platform/FR-072`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    extensions = Verifier.get_entities(dsl, [:extensions])

    errors =
      for {entity, index} <- Enum.with_index(extensions),
          message = problem(entity.module, Enum.take(extensions, index)),
          message != nil do
        Support.error(dsl, [:extensions, entity.module], entity, message)
      end

    Support.verdict(errors)
  end

  defp problem(module, earlier) do
    cond do
      Enum.any?(earlier, &(&1.module == module)) ->
        "extension #{inspect(module)} is registered twice"

      not Lagrange.Extension.extension?(module) ->
        "extension #{inspect(module)} does not implement Lagrange.Extension"

      true ->
        nil
    end
  end
end
