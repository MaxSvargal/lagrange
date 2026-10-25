defmodule Axonn.Tenancy.HouseNameTest do
  @moduledoc """
  The house tenant's name (`tenancy/FR-009`, `Changes.HouseName`). A customer
  organization named "Axonn" -- `ops/host/bootstrap-account.sh`'s default --
  must not stop the first operator being created.
  """
  # Sync: house_tenant -- the house tenant is one row per database.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Platform.TestSupport.Generators

  defp email, do: "operator-#{System.unique_integer([:positive])}@example.test"

  @tag subject: "Axonn.Operators/house-named-axonn-name-free"
  test "the house is named Axonn when the name is free" do
    assert Axonn.Tenancy.provision_house_tenant!(authorize?: false).name == "Axonn"
  end

  @tag subject: "Axonn.Operators/organization-named-axonn-leaves-house"
  test "an organization named Axonn leaves the house Axonn house, and operators are created" do
    customer = Generators.Tenancy.generate(Generators.Tenancy.tenant(name: "Axonn"))

    assert {:ok, first} = Axonn.Operators.create_operator(email(), authorize?: false)
    assert {:ok, second} = Axonn.Operators.create_operator(email(), authorize?: false)

    house = Ash.get!(Axonn.Tenancy.Tenant, first.house_tenant_id, authorize?: false)
    assert house.name == "Axonn house"
    assert house.house?
    assert house.id != customer.id
    assert second.house_tenant_id == house.id
  end
end
