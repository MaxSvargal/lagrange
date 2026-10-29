defmodule Lagrange.ModelAccess.Cli.GrantsSweepTest do
  # Sync: named_process -- the grant registry is one named table another test may own.
  use ExUnit.Case, async: false

  alias Lagrange.ModelAccess.Cli.Grants

  setup do
    start_supervised!(Grants)
    :ok
  end

  @tag scenario: "model-access/FR-054/S1"
  test "the sweep revokes a grant older than a day with its counters and keeps a younger one" do
    old = Grants.grant({:variant, "v-old", "/w"})
    young = Grants.grant({:variant, "v-young", "/w"})
    :ok = Grants.spend(old, "render")

    {:ok, %{granted_at: at}} = Grants.lookup(old)
    {:ok, grant} = Grants.lookup(young)
    :ets.insert(Grants, {young, %{grant | granted_at: at + :timer.hours(2)}})

    assert Grants.sweep(at + :timer.hours(25)) == 1
    assert Grants.lookup(old) == :error
    assert :ets.lookup(Grants, {old, "render"}) == []
    assert {:ok, %{variant_id: "v-young"}} = Grants.lookup(young)
  end
end
