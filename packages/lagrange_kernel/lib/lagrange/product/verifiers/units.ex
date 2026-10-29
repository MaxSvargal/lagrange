defmodule Lagrange.Product.Verifiers.Units do
  @moduledoc "Every meter counts in a known unit (`platform/FR-035`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    units = Lagrange.Product.units()

    errors =
      for meter <- Verifier.get_entities(dsl, [:meters]), meter.unit not in units do
        Support.error(
          dsl,
          [:meters, meter.name],
          meter,
          "meter #{inspect(meter.name)} counts in #{inspect(meter.unit)}, not one of #{inspect(units)}"
        )
      end

    Support.verdict(errors)
  end
end
