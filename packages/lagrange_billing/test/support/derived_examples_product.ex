defmodule Lagrange.Billing.DerivedExamplesTest.Product do
  @moduledoc """
  Billing's product for the derived examples: the platform's tenants and
  actors, with the platform admin as the member, since billing's writes admit
  only a platform admin; it acts in any tenant (`crosses_tenants/0`), so the
  `another_tenant` examples run as a member of another tenant
  (`verification/FR-9117`). `seed/3` builds a `Lagrange.Billing.CreditGrant`,
  whose check `credits_left_within_credits` refuses a row drawn column by
  column (`verification/FR-9112`): it keeps every attribute it is given and
  keeps `credits_left` within `credits`.
  """
  @behaviour Lagrange.Examples.Product

  alias Lagrange.Billing.CreditGrant
  alias Lagrange.Platform.TestSupport.ExamplesProduct, as: Platform

  # The largest credits a grant holds unless told: any draw the generator
  # makes of a positive integer fits in it.
  @credits 2_147_483_647

  defdelegate tenant(opts), to: Platform
  defdelegate actor(kind, tenant), to: Platform
  defdelegate tenant_state(tenant, state), to: Platform
  defdelegate actor_kinds, to: Platform
  defdelegate tenant_states, to: Platform
  defdelegate scope(tenant, actor), to: Platform
  defdelegate probe_tenant, to: Platform
  defdelegate sandbox(tags), to: Platform

  def member, do: :platform_admin

  def crosses_tenants, do: [:platform_admin]

  def seeds, do: [CreditGrant]

  def seed(CreditGrant, attributes, _tenant) do
    credits =
      Map.get_lazy(attributes, :credits, fn ->
        max(Map.get(attributes, :credits_left, @credits), 1)
      end)

    defaults = %{
      pack_key: "pack",
      credits: credits,
      credits_left: credits,
      expires_at: DateTime.add(DateTime.utc_now(), 30, :day),
      provider: "test",
      payment_ref: "payment-#{Ash.UUID.generate()}",
      amount: 100,
      currency: "USD"
    }

    Ash.Seed.seed!(CreditGrant, Map.merge(defaults, attributes))
  end
end
