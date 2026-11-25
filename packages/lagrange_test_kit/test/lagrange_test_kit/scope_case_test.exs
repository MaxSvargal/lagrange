defmodule KitTest.ScopeCase do
  @moduledoc false
  use LagrangeTestKit.DataCase, scope: KitTest.ScopeProduct
end

defmodule LagrangeTestKit.ScopeCaseTest do
  @moduledoc """
  `testing/FR-1269`: a kit case builds one scope per test from the tags
  `tenant:` and `actor:`, a test without them gets the product's defaults,
  and `:system` is the one way to authorization off.
  """
  # protects: testing/FR-1269
  use KitTest.ScopeCase

  alias KitTest.ScopeProduct
  alias KitTest.ScopeProduct.Card

  @tag scenario: "testing/FR-1269/S1"
  @tag subject: "testing/FR-1269/S1/the-scope-follows-the-tags"
  @tag actor: :clerk
  @tag tenant: :closed
  test "an action runs as the tagged kind in the test's tenant, and an owner's policy refuses it",
       %{
         scope: scope,
         tenant: tenant,
         actor: actor
       } do
    assert %{role: :clerk} = actor
    assert tenant.state == :closed

    assert {:ok, %Card{tenant_id: id}} = create(:open, scope)
    assert id == tenant.id
    assert {:error, %Ash.Error.Forbidden{}} = create(:owner_only, scope)
  end

  @tag scenario: "testing/FR-1269/S1"
  @tag subject: "testing/FR-1269/S1/an-owner"
  @tag actor: :owner
  test "the owner's kind is admitted", %{scope: scope} do
    assert {:ok, %Card{}} = create(:owner_only, scope)
  end

  @tag scenario: "testing/FR-1269/S2"
  @tag subject: "testing/FR-1269/S2/no-tags"
  test "a test with no tags gets the default tenant and kind", %{scope: scope, tenant: tenant} do
    opts = Ash.Scope.to_opts(scope)
    assert %{role: role} = opts[:actor]
    assert role == ScopeProduct.member()
    assert opts[:tenant] == tenant.id
    assert tenant.state == :open
    refute Keyword.has_key?(opts, :authorize?)
  end

  @tag scenario: "testing/FR-1269/S3"
  @tag subject: "testing/FR-1269/S3/system-bypasses-policies"
  @tag actor: :system
  test "the system kind runs an action every policy refuses", %{scope: scope, actor: actor} do
    assert actor == nil

    assert {:error, %Ash.Error.Forbidden{}} =
             create(:nobody, %{tenant: scope.tenant.id, actor: nil})

    assert {:ok, %Card{}} = create(:nobody, scope)
  end

  @tag subject: "testing/FR-1269/seed-takes-a-scope"
  test "a seed takes the scope in place of the tenant", %{scope: scope, tenant: tenant} do
    assert %Card{tenant_id: id} = seed!(Card, [title: "seeded"], scope: scope)
    assert id == tenant.id

    assert_raise ArgumentError, ~r/scope: or tenant:/, fn ->
      seed!(Card, [title: "both"], scope: scope, tenant: tenant.id)
    end
  end

  @tag subject: "testing/FR-1269/unknown-tag"
  test "a tag naming no kind or state of the product raises, naming both" do
    for tags <- [%{actor: :pirate}, %{tenant: :sunk}] do
      error =
        assert_raise ArgumentError, fn -> LagrangeTestKit.Scope.context(tags, ScopeProduct) end

      assert error.message =~ ~r/:pirate|:sunk/
      assert error.message =~ "ScopeProduct"
    end
  end

  defp create(action, scope) do
    Card
    |> Ash.Changeset.for_create(action, %{title: "first"}, scope: scope)
    |> Ash.create()
  end
end
