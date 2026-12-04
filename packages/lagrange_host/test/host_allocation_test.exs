defmodule LagrangeHost.HostAllocationTest do
  @moduledoc "`deployment/FR-228`, `deployment/FR-094/S2`: a tenant's numbers from its index."
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeHost.Allocation
  alias LagrangeHost.Inventory

  defp tenant(name, index), do: %{"name" => name, "index" => index}

  defp rows!(tenants) do
    {:ok, rows} = Allocation.rows(tenants)
    rows
  end

  defp indexes(min) do
    list_of(boolean(), length: 16)
    |> map(fn bits -> for {true, i} <- Enum.zip(bits, 0..15), do: i end)
    |> filter(&(length(&1) >= min))
  end

  defp subids(%{"subid_start" => start, "subid_count" => count}), do: start..(start + count - 1)

  describe "deployment/FR-228/S1" do
    @describetag scenario: "deployment/FR-228/S1"

    @tag subject: "deployment/FR-228/S1"
    test "index 0 and 1 are the live host's numbers" do
      domains = ["shop.example", "www.shop.example"]
      shop = %{"name" => "shop", "index" => 1, "domains" => domains}

      assert rows!([shop, tenant("demo", 0)]) == [
               %{
                 "name" => "demo",
                 "index" => 0,
                 "slots" => %{
                   "a" => %{"port_base" => 4000, "dist_port" => 4370},
                   "b" => %{"port_base" => 4100, "dist_port" => 4470}
                 },
                 "epmd_port" => 4369,
                 "subid_start" => 200_000,
                 "subid_count" => 65_536,
                 "db_connections" => 22
               },
               %{
                 "name" => "shop",
                 "index" => 1,
                 "domains" => domains,
                 "routes" => [
                   %{"name" => "web", "hosts" => domains, "port_offset" => 0},
                   %{"name" => "admin", "hosts" => ["admin.shop.example"], "port_offset" => 5}
                 ],
                 "slots" => %{
                   "a" => %{"port_base" => 4200, "dist_port" => 4570},
                   "b" => %{"port_base" => 4300, "dist_port" => 4670}
                 },
                 "epmd_port" => 4371,
                 "subid_start" => 265_536,
                 "subid_count" => 65_536,
                 "db_connections" => 22
               }
             ]
    end
  end

  describe "deployment/FR-228/S2" do
    @describetag scenario: "deployment/FR-228/S2"

    @tag subject: "deployment/FR-228/S2"
    property "no two allocations meet, and none lands on a reserved port" do
      check all(
              indexes <- indexes(1),
              max_runs: 60
            ) do
        rows = rows!(Enum.map(indexes, &tenant("t#{&1}", &1)))

        assert Inventory.port_overlap(rows, Inventory.reserved_ports()) == :ok

        for [x, y] <- pairs(rows),
            do: assert(Range.disjoint?(subids(x), subids(y)), "#{x["name"]} #{y["name"]}")
      end
    end

    @tag subject: "deployment/FR-228/S2"
    test "a reserved port inside a slot range fails the check, naming both claimants" do
      rows = rows!([tenant("demo", 0), tenant("shop", 1)])
      reserved = Inventory.reserved_ports() ++ [%{"port" => 4203, "claimant" => "a new service"}]

      assert Inventory.port_overlap(rows, reserved) ==
               {:error, "shop and a new service both claim port 4203"}
    end

    defp pairs([]), do: []
    defp pairs([x | rest]), do: Enum.map(rest, &[x, &1]) ++ pairs(rest)
  end

  describe "deployment/FR-228/S3" do
    @describetag scenario: "deployment/FR-228/S3"

    @tag subject: "deployment/FR-228/S3"
    property "removing a tenant leaves every other row as it was" do
      check all(
              indexes <- indexes(2),
              gone <- member_of(indexes),
              max_runs: 60
            ) do
        tenants = Enum.map(indexes, &tenant("t#{&1}", &1))
        kept = Enum.reject(tenants, &(&1["index"] == gone))

        assert rows!(kept) == Enum.reject(rows!(tenants), &(&1["index"] == gone))
      end
    end

    @tag subject: "deployment/FR-228/S3"
    test "index 0 retired, index 1 holds and a new tenant at 2 takes the next block" do
      assert [shop, next] = rows!([tenant("shop", 1), tenant("next", 2)])
      assert shop == hd(tl(rows!([tenant("demo", 0), tenant("shop", 1)])))

      assert %{
               "slots" => %{
                 "a" => %{"port_base" => 4400, "dist_port" => 4770},
                 "b" => %{"port_base" => 4500, "dist_port" => 4870}
               },
               "epmd_port" => 4373,
               "subid_start" => 331_072
             } = next
    end
  end

  describe "deployment/FR-228/S6" do
    @describetag scenario: "deployment/FR-228/S6"

    @tag subject: "deployment/FR-228/S6"
    test "a reused index is refused naming both rows" do
      assert Allocation.rows([tenant("demo", 0), tenant("shop", 0)]) ==
               {:error,
                "demo and shop both set index 0; an index is never reused, so give one the next free index"}
    end

    @tag subject: "deployment/FR-228/S6"
    test "an index above 15 is refused naming every such row" do
      assert {:error, message} =
               Allocation.rows([tenant("demo", 0), tenant("shop", 16), %{"name" => "next"}])

      assert message =~ "shop sets index 16 and next sets no index; an index runs from 0 to 15"
      refute message =~ "demo"
    end

    @tag subject: "deployment/FR-228/S6"
    test "a name listed twice and a row with no name are refused" do
      assert Allocation.rows([tenant("shop", 0), tenant("shop", 1)]) ==
               {:error, "shop is listed twice in lagrange_tenants"}

      assert Allocation.rows([%{"index" => 0}]) ==
               {:error, "every row of lagrange_tenants needs a name"}
    end
  end

  describe "deployment/FR-094/S2" do
    @describetag scenario: "deployment/FR-094/S2"

    @tag subject: "deployment/FR-094/S2"
    test "two products on one index are refused naming both" do
      assert {:error, message} = Allocation.rows([tenant("demo", 1), tenant("shop", 1)])
      assert message =~ "demo and shop both set index 1"
    end
  end

  describe "deployment/FR-237/S6" do
    @describetag scenario: "deployment/FR-237/S6"

    @tag subject: "deployment/FR-237/S6"
    test "a tenant name with a hyphen is refused naming the row" do
      assert {:error, message} = Allocation.rows([tenant("demo", 0), tenant("demo-two", 1)])
      assert message =~ "demo-two holds a -, and a tenant name holds none"
    end
  end
end
