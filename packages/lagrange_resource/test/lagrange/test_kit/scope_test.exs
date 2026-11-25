defmodule Lagrange.TestKit.ScopeTest do
  @moduledoc "`testing/FR-1266`: a test states its tenant and actor once, and the action under test still names them."
  use ExUnit.Case, async: true
  use Lagrange.TestKit.Scope, product: Lagrange.Resource.Test.ExamplesProduct

  alias Lagrange.Resource.Test.ExamplesProduct.{Clerk, Company}

  defmodule Cards do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Card do
    @moduledoc false
    use Ash.Resource, domain: Cards, data_layer: Ash.DataLayer.Ets

    ets do
      private?(true)
    end

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:title, :string, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, create: [:tenant_id, :title]])
    end
  end

  @tag actor: :clerk
  @tag scenario: "testing/FR-1266/S1"
  test "a builder uses the test's tenant, and the actor is the tagged kind", context do
    card = build(context, Card, title: "first")

    assert [%Card{id: id}] = Ash.read!(Card, scope: context.scope)
    assert id == card.id
    assert %Clerk{role: :clerk, company_id: company} = context.actor
    assert %Company{id: ^company} = context.tenant
    assert card.tenant_id == company
  end

  @tag scenario: "testing/FR-1266/S2"
  test "the scope never reaches an unscoped call", context do
    build(context, Card, title: "first")

    assert {:error, %Ash.Error.Invalid{errors: errors}} = Ash.read(Card)
    assert Enum.any?(errors, &match?(%Ash.Error.Invalid.TenantRequired{}, &1))
    assert %Clerk{role: :clerk} = context.actor
  end

  @tag scenario: "testing/FR-1266/S3"
  test "another tenant's scope sees no rows of this one", %{scope: scope} = context do
    build(context, Card, title: "first")
    other = elsewhere(scope)

    assert other.tenant.id != scope.tenant.id
    assert [] = Ash.read!(Card, scope: other)
    assert [_card] = Ash.read!(Card, scope: as(scope, :viewer))
    assert %Clerk{role: :viewer} = as(scope, :viewer).actor
  end
end
