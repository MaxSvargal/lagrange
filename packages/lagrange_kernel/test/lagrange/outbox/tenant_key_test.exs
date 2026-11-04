defmodule Lagrange.Outbox.TenantKeyTest do
  @moduledoc """
  `platform/FR-126`: an outbox key is unique per tenant. Two tenants that
  record one effect with one key each get a run; one tenant repeating it
  gets `:duplicate`; a platform entry with no tenant stays unique by effect
  and key. The invitation's declared effect stands in for any effect.
  """
  use Lagrange.Platform.DataCase, async: true

  # protects: platform/FR-126 -- one tenant's outbox key never swallows another's

  require Ash.Query

  alias Lagrange.Resource.Effects
  alias Lagrange.Resource.Effects.Testing
  alias Lagrange.Platform.TestSupport.Generators

  @key "2026-10"

  defp record(tenant_id) do
    Lagrange.Outbox.record(%{
      effect: :send_invitation,
      key: @key,
      resource: Lagrange.Accounts.Invitation,
      action: :invite,
      tenant_id: tenant_id,
      payload: %{"tenant_id" => tenant_id},
      retry: 1
    })
  end

  defp runs do
    Lagrange.Outbox.Run
    |> Ash.Query.filter(effect == "send_invitation" and key == ^@key)
    |> Ash.read!(authorize?: false)
  end

  defp ran do
    receive do
      {:ran, payload} -> [payload["tenant_id"] | ran()]
    after
      0 -> []
    end
  end

  setup do
    parent = self()

    Effects.bind(:send_invitation, fn payload, _context ->
      send(parent, {:ran, payload})
      :ok
    end)

    %{a: Generators.Tenancy.active_tenant(), b: Generators.Tenancy.active_tenant()}
  end

  @tag scenario: "platform/FR-126/S1"
  test "two tenants with one key both run", %{a: a, b: b} do
    assert {:ok, :recorded} = record(a.id)
    assert {:ok, :recorded} = record(b.id)
    assert length(runs()) == 2

    Testing.run_effects()
    assert Enum.sort(ran()) == Enum.sort([a.id, b.id])
  end

  @tag scenario: "platform/FR-126/S2"
  test "one tenant repeats a key", %{a: a} do
    assert {:ok, :recorded} = record(a.id)
    Testing.run_effects()
    assert ran() == [a.id]

    assert {:ok, :duplicate} = record(a.id)
    Testing.run_effects()
    assert ran() == []
    assert length(runs()) == 1
  end

  @tag subject: "platform/FR-126/a-platform-entry-stays-unique-by-effect-and-key"
  test "a platform entry with no tenant stays unique by effect and key" do
    assert {:ok, :recorded} = record(nil)
    assert {:ok, :duplicate} = record(nil)
    assert length(runs()) == 1
  end
end
