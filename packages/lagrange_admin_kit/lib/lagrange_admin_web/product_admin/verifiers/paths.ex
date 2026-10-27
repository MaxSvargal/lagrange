defmodule LagrangeAdminWeb.ProductAdmin.Verifiers.Paths do
  @moduledoc """
  A product's page takes no platform page's path, is declared once and sits
  in a known sidebar group; a tenant section takes no platform section's
  name and is declared once (`admin-console/FR-058`, `admin-console/FR-059`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias LagrangeAdminWeb.ProductAdmin.{Validate, Verifiers}

  @impl Spark.Dsl.Verifier
  def verify(dsl),
    do: dsl |> Verifiers.declaration() |> Validate.paths() |> Verifiers.raise_all(dsl)
end
