defmodule Lagrange.Product.Verifiers.Unique do
  @moduledoc """
  Each subject, channel, kind, meter, source, language, direction and provider
  is declared once (`platform/FR-035`, `platform/FR-295`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Product.{Channel, Direction, Locale}
  alias Lagrange.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @sections [
    integrations: "provider",
    notifications: "subject",
    guidance: "kind",
    meters: "meter",
    inbound: "source",
    locales: "language"
  ]

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    errors =
      for {section, word} <- @sections,
          {entity, index} <- Enum.with_index(Verifier.get_entities(dsl, [section])),
          earlier = Enum.take(Verifier.get_entities(dsl, [section]), index),
          Enum.any?(earlier, &(&1.__struct__ == entity.__struct__ and id(&1) == id(entity))) do
        Support.error(
          dsl,
          [section, id(entity)],
          entity,
          "#{word(entity, word)} #{inspect(id(entity))} is declared twice"
        )
      end

    Support.verdict(errors)
  end

  defp id(%Locale{code: code}), do: code
  defp id(entity), do: entity.name

  defp word(%Channel{}, _word), do: "channel"
  defp word(%Direction{}, _word), do: "direction"
  defp word(_entity, word), do: word
end
