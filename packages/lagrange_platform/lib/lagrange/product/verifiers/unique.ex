defmodule Lagrange.Product.Verifiers.Unique do
  @moduledoc "Each subject, channel, kind, meter and source is declared once (`platform/FR-035`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Product.Channel
  alias Lagrange.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @sections [notifications: "subject", guidance: "kind", meters: "meter", inbound: "source"]

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    errors =
      for {section, word} <- @sections,
          {entity, index} <- Enum.with_index(Verifier.get_entities(dsl, [section])),
          earlier = Enum.take(Verifier.get_entities(dsl, [section]), index),
          Enum.any?(earlier, &(&1.__struct__ == entity.__struct__ and &1.name == entity.name)) do
        Support.error(
          dsl,
          [section, entity.name],
          entity,
          "#{word(entity, word)} #{inspect(entity.name)} is declared twice"
        )
      end

    Support.verdict(errors)
  end

  defp word(%Channel{}, _word), do: "channel"
  defp word(_entity, word), do: word
end
