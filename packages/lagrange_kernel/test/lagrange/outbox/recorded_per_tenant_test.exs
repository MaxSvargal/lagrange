defmodule Lagrange.Outbox.RecordedPerTenantTest do
  @moduledoc """
  `platform/FR-140`: an outbox key counts as recorded only in the tenant
  that recorded it, and a tenant effect asked about without a tenant
  raises rather than answer from every tenant.
  """
  use Lagrange.Platform.DataCase, async: true

  # protects: platform/FR-140 -- the outbox never answers one tenant from another's rows

  alias Lagrange.Platform.TestSupport.Generators

  defp record(effect, key, tenant_id) do
    {:ok, :recorded} =
      Lagrange.Outbox.record(%{
        effect: effect,
        key: key,
        resource: __MODULE__,
        action: :create,
        tenant_id: tenant_id,
        payload: %{},
        retry: 1
      })
  end

  setup do
    %{a: Generators.Tenancy.active_tenant(), b: Generators.Tenancy.active_tenant()}
  end

  @tag scenario: "platform/FR-140/S1"
  test "a key recorded in one tenant is not recorded in another", %{a: a, b: b} do
    key = "k1-#{System.unique_integer([:positive])}"
    record(:invite_mail, key, a.id)

    refute Lagrange.Outbox.recorded?(:invite_mail, key, b.id)
    assert Lagrange.Outbox.recorded?(:invite_mail, key, a.id)
  end

  @tag scenario: "platform/FR-140/S2"
  test "a tenant effect asked about without a tenant raises naming it", %{a: a} do
    key = "k1-#{System.unique_integer([:positive])}"
    record(:invite_mail, key, a.id)

    assert_raise ArgumentError, ~r/invite_mail/, fn ->
      Lagrange.Outbox.recorded?(:invite_mail, key, nil)
    end

    assert_raise ArgumentError, ~r/invite_mail/, fn ->
      Lagrange.Outbox.recorded?(:invite_mail, "another-#{key}")
    end
  end

  @tag subject: "platform/FR-140/a-platform-effect-is-checked-without-a-tenant"
  test "a platform effect is checked without a tenant" do
    key = "p1-#{System.unique_integer([:positive])}"
    record(:platform_mail, key, nil)

    assert Lagrange.Outbox.recorded?(:platform_mail, key)
    refute Lagrange.Outbox.recorded?(:platform_mail, "other-#{key}", nil)
  end
end
