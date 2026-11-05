defmodule Lagrange.Accounts.SignInPolicyTest do
  @moduledoc "Binding to an organization asks the product's authority (`accounts/FR-060`)."
  # protects: a binding the product refused, and a stranger reaching the product's question
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.Binding
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    tenant = Generators.Tenancy.active_tenant()
    other = Generators.Tenancy.active_tenant()
    {member, password} = Generators.Accounts.confirmed_user()
    {operator, _} = Generators.Accounts.confirmed_user()
    operator = Ash.Seed.update!(operator, %{operator_id: Ash.UUID.generate()})
    {stranger, _} = Generators.Accounts.confirmed_user()

    Generators.Accounts.membership(member, tenant)
    Generators.Accounts.membership(operator, tenant)
    Generators.Accounts.membership(stranger, other)

    %{
      tenant: tenant,
      member: member,
      password: password,
      operator: operator,
      stranger: stranger
    }
  end

  @tag scenario: "accounts/FR-060/S1"
  test "a closed organization refuses a member and admits an operator", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, {:refuse, "Closed for maintenance"})

    assert {:error, :refused_by_product} = Binding.bind(ctx.member, ctx.tenant.id)
    assert {:error, :refused_by_product} = Binding.verify(ctx.member, ctx.tenant.id)
    assert {:error, :refused_by_product} = Binding.verify_organizations(ctx.member, ctx.tenant.id)

    assert {:ok, scope} = Binding.bind(ctx.operator, ctx.tenant.id)
    assert scope.tenant.id == ctx.tenant.id
    assert Authority.admit_calls(ctx.operator) == []
  end

  @tag subject: "Lagrange.Accounts.SignInPolicy/another-organization-refused-before-authority"
  test "a person of another organization is refused before the authority is asked", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, :admit)

    assert {:error, :not_a_member} = Binding.bind(ctx.stranger, ctx.tenant.id)
    assert {:error, :not_a_member} = Binding.verify_organizations(ctx.stranger, ctx.tenant.id)
    assert Authority.admit_calls(ctx.stranger) == []
  end

  @tag scenario: "accounts/FR-060/S2"
  test "an aged password is changed before the binding completes", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, {:user, ctx.member.id, :change_password})

    assert {:error, :password_change_required} = Binding.bind(ctx.member, ctx.tenant.id)
    assert {:error, :password_change_required} = Binding.verify(ctx.member, ctx.tenant.id)

    ctx.member
    |> Ash.Changeset.for_update(
      :change_password,
      %{
        current_password: ctx.password,
        password: "a fresh password",
        password_confirmation: "a fresh password"
      },
      authorize?: false
    )
    |> Ash.update!()

    Authority.sign_in(ctx.tenant.id, :admit, :admit)
    assert {:ok, _scope} = Binding.bind(ctx.member, ctx.tenant.id)
  end

  @tag subject: "Lagrange.Accounts.SignInPolicy/raising-authority-refuses-binding"
  test "a raising authority refuses the binding", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, :raise)

    assert {:error, :refused_by_product} = Binding.bind(ctx.member, ctx.tenant.id)
  end

  @tag subject: "Lagrange.Accounts.SignInPolicy/product-without-authority-binds-as-before"
  test "a product without an authority binds as before", ctx do
    with_config(:lagrange_kernel, product: Lagrange.Platform.Test.FixtureProduct)

    assert {:ok, _scope} = Binding.bind(ctx.member, ctx.tenant.id)
  end
end
