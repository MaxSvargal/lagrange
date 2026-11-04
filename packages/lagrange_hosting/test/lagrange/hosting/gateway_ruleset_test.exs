defmodule Lagrange.Hosting.GatewayRulesetTest do
  @moduledoc "`deployment/FR-215/S2`: the gateway host's ruleset accepts loopback first."
  use ExUnit.Case, async: true

  @ruleset Path.expand("../../../priv/ansible/roles/gateway/files/nftables.conf", __DIR__)

  defp input_chain do
    [_, rest] = @ruleset |> File.read!() |> String.split("chain input {")
    [chain, _] = String.split(rest, "chain forward {")

    chain
    |> String.split("\n", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
  end

  describe "deployment/FR-215/S2" do
    @describetag scenario: "deployment/FR-215/S2"

    @tag subject: "deployment/FR-215/S2"
    test "loopback is accepted ahead of the conntrack rules" do
      assert Enum.take(input_chain(), 5) == [
               "type filter hook input priority filter; policy drop;",
               ~s(counter comment "{{ lagrange_product }}-managed-ruleset"),
               "iif lo accept",
               "ct state established,related accept",
               "ct state invalid drop"
             ]
    end
  end
end
