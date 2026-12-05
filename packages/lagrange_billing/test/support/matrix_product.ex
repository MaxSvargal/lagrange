defmodule Lagrange.Billing.MatrixProduct do
  @moduledoc """
  Billing's product for the mounted access matrix (`testing/FR-1636`): the platform's tenants and
  actors, where the member is an ordinary tenant member, so the matrix pins that billing's writes
  refuse a member and admit the platform admin. A `CreditGrant` is seeded whole by the product of
  the hand derived suite (`Lagrange.Billing.DerivedExamplesTest.Product`).
  """
  @behaviour Lagrange.Examples.Product

  alias Lagrange.Billing.DerivedExamplesTest.Product, as: Seeded
  alias Lagrange.Platform.TestSupport.ExamplesProduct, as: Platform

  defdelegate tenant(opts), to: Platform
  defdelegate actor(kind, tenant), to: Platform
  defdelegate tenant_state(tenant, state), to: Platform
  defdelegate actor_kinds, to: Platform
  defdelegate tenant_states, to: Platform
  defdelegate scope(tenant, actor), to: Platform
  defdelegate probe_tenant, to: Platform
  defdelegate sandbox(tags), to: Platform
  defdelegate seeds, to: Seeded
  defdelegate seed(resource, attributes, tenant), to: Seeded

  def member, do: :member

  def crosses_tenants, do: [:platform_admin]
end
