defmodule Lagrange.Product.Verifiers.PlatformOwned do
  @moduledoc """
  A product declares no notification subject, guidance kind or language the
  platform owns (`platform/FR-035/S2`, `S6`): English is always there.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Product.{Channel, Locale}
  alias Lagrange.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    owned = [
      {:notifications, "notification subject", Lagrange.Product.platform_subjects()},
      {:guidance, "guidance kind", Lagrange.Product.platform_kinds()},
      {:locales, "language", [:en]}
    ]

    errors =
      for {section, word, platform} <- owned,
          entity <- Verifier.get_entities(dsl, [section]),
          not is_struct(entity, Channel),
          id(entity) in platform do
        Support.error(
          dsl,
          [section, id(entity)],
          entity,
          "the #{word} #{inspect(id(entity))} is the platform's own; choose another name"
        )
      end

    Support.verdict(errors)
  end

  defp id(%Locale{code: code}), do: code
  defp id(entity), do: entity.name
end
