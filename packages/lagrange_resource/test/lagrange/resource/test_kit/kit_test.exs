defmodule Lagrange.Resource.TestKit.KitTest do
  @moduledoc """
  `testing/FR-1267`, `testing/FR-1268`: the resource kit passes the kits
  check (every law has a mutant and a requirement `openspec/` declares), and
  its facts on a fixture split into covered, `custom` and uncovered.
  """
  # protects: testing/FR-1267, testing/FR-1268
  use ExUnit.Case, async: true

  alias Lagrange.Resource.TestKit.Kit
  alias Mix.Tasks.LagrangeTestKit.Inventory

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Ticket do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource.Verification]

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
      attribute(:code, :string, allow_nil?: false, public?: true)
      attribute(:status, :atom, default: :open, public?: true)
    end

    identities do
      identity(:by_code, [:code], pre_check_with: Domain)
    end

    actions do
      defaults([:read, create: [:tenant_id, :code]])

      update :close do
        change(set_attribute(:status, :closed))
      end

      update :reopen do
        change(set_attribute(:status, :open))
      end
    end

    verification do
      outcomes(:close, [:ok])
      transition(:close, from: [:open])
      untested(:reopen, "reopened only by an operator's console")
      state(:open, status: :open)
    end
  end

  @tag subject: "testing/FR-1267/resource-kit-has-every-part"
  test "the resource kit has every part, and each law grades a declared requirement" do
    assert Kit in LagrangeTestKit.Kit.all()
    assert LagrangeTestKit.Kit.check(apps: [], kits: [Kit]) == []
  end

  @tag subject: "testing/FR-1268/resource-kit-inventory-of-a-fixture"
  test "the inventory of a fixture names the covered, custom and uncovered facts" do
    entry = Inventory.entry(Ticket, [Kit])
    by_fact = Map.new(entry.facts)

    assert {:law, %{key: :base_example, requirement: "verification/FR-059"}} =
             by_fact[{:action, :close}]

    assert {:law, %{key: :outcome_property}} = by_fact[{:outcome, :close}]
    assert {:law, %{key: :transition_refusals}} = by_fact[{:transition, :close}]
    assert {:law, %{key: :sequence}} = by_fact[{:state, :open}]
    assert {:law, %{key: :tenant_required}} = by_fact[{:tenancy, Ticket}]
    assert {:law, %{key: :identity}} = by_fact[{:identity, :by_code}]
    assert {:law, %{key: :round_trip}} = by_fact[{:attribute, :code}]
    assert by_fact[{:action, :reopen}] == {:custom, "reopened only by an operator's console"}
    assert entry.custom == 1
  end

  @tag subject: "testing/FR-1267/resource-kit-tenant-law-runs"
  test "the tenant law runs over a multitenant fixture" do
    law = Enum.find(Kit.laws(Lagrange.Resource.Verification), &(&1.key == :tenant_required))
    assert %{checked: [_ | _]} = law.run.(Ticket)
  end
end
