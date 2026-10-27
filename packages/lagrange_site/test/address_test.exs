defmodule LagrangeSite.AddressTest do
  @moduledoc "`LagrangeSite.Address.resolve/2` with no destination policy (`design/FR-016`)."
  use ExUnit.Case, async: true

  alias LagrangeSite.Address

  @tag subject: "LagrangeSite.Address.resolve/2/no-destination-refuses-every-address"
  test "with no destination, a public address is refused too" do
    assert {:error, %{kind: :destination_unset, url: "https://reference.test/page"}} =
             Address.resolve("https://reference.test/page",
               resolver: fn _host -> {:ok, [{93, 184, 216, 34}]} end
             )
  end
end
