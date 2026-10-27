defmodule Lagrange.Product.Verifiers.PlatformOwned do
  @moduledoc """
  A product declares no notification subject or guidance kind the platform
  owns (`platform/FR-035/S2`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Product.Channel
  alias Lagrange.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    owned = [
      {:notifications, "notification subject", Lagrange.Product.platform_subjects()},
      {:guidance, "guidance kind", Lagrange.Product.platform_kinds()}
    ]

    errors =
      for {section, word, platform} <- owned,
          entity <- Verifier.get_entities(dsl, [section]),
          not is_struct(entity, Channel),
          entity.name in platform do
        Support.error(
          dsl,
          [section, entity.name],
          entity,
          "the #{word} #{inspect(entity.name)} is the platform's own; choose another name"
        )
      end

    Support.verdict(errors)
  end
end
