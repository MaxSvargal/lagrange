defmodule LagrangeAdminWeb.ProductAdmin.Verifiers.Modules do
  @moduledoc "Every module a product admin declaration names exists (`admin-console/FR-059`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias LagrangeAdminWeb.ProductAdmin.{Validate, Verifiers}

  @impl Spark.Dsl.Verifier
  def verify(dsl),
    do: dsl |> Verifiers.declaration() |> Validate.modules() |> Verifiers.raise_all(dsl)
end
