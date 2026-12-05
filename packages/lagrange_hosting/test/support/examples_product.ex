defmodule Lagrange.Hosting.Test.ExamplesProduct do
  @moduledoc """
  Hosting's product for the derived examples: the platform's tenants and
  actors, with the member acting through `Lagrange.Hosting.Actor`, the one
  seam the product calls hosting's owner-checked resources through. Their
  policies compare a row's `owner_ref` with the actor's, and the platform's
  member is a user, who carries none, so every owner-checked action refused
  it; the kit seeds a row's `owner_ref` with the tenant's id, the value
  `Lagrange.Hosting.Actor.for_tenant_id/1` puts on the actor.
  """
  @behaviour Lagrange.Examples.Product

  alias Lagrange.Platform.TestSupport.ExamplesProduct, as: Platform

  defdelegate tenant(opts), to: Platform
  defdelegate tenant_state(tenant, state), to: Platform
  defdelegate actor_kinds, to: Platform
  defdelegate tenant_states, to: Platform
  defdelegate scope(tenant, actor), to: Platform
  defdelegate probe_tenant, to: Platform
  defdelegate sandbox(tags), to: Platform
  defdelegate member, to: Platform

  def actor(:member, tenant), do: Lagrange.Hosting.Actor.for_tenant_id(tenant.id)
  def actor(kind, tenant), do: Platform.actor(kind, tenant)
end
