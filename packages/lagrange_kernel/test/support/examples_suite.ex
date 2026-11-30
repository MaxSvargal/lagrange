defmodule Lagrange.Platform.Test.SandboxedExamples do
  @moduledoc """
  The platform's examples product for the package's own derived suites
  (`verification/FR-1233`): its member a registered user holding a membership of
  the tenant, so a policy that reads memberships admits it (the unsaved tenant
  of the compile-time probe gets the plain member), and the package's database
  sandbox.
  """
  @behaviour Lagrange.Examples.Product

  alias Lagrange.Platform.TestSupport.ExamplesProduct
  alias Lagrange.Platform.TestSupport.Generators.Accounts

  defdelegate tenant(opts), to: ExamplesProduct
  defdelegate tenant_state(tenant, state), to: ExamplesProduct
  defdelegate tenant_states, to: ExamplesProduct
  defdelegate member, to: ExamplesProduct
  defdelegate scope(tenant, actor), to: ExamplesProduct
  defdelegate probe_tenant, to: ExamplesProduct

  def actor(:member, %{__meta__: %{state: :built}}), do: Accounts.normal_actor()

  def actor(:member, tenant) do
    {user, _password} = Accounts.user()
    Accounts.membership(user, tenant)
    user
  end

  def actor(kind, tenant), do: ExamplesProduct.actor(kind, tenant)

  def actor_kinds, do: [:member, :platform_admin]

  def sandbox(tags), do: Lagrange.Platform.DataCase.setup_sandbox(tags)
end
