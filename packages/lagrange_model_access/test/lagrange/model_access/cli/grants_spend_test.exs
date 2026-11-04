defmodule Lagrange.ModelAccess.Cli.GrantsSpendTest do
  # Sync: named_process -- the grant registry is one named table another test may own.
  use ExUnit.Case, async: false

  alias Lagrange.ModelAccess.Cli.Grants

  setup do
    start_supervised!(Grants)
    :ok
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Grants/over-ceiling-answers-calls-left"
  test "a call past its ceiling answers the calls each other tool of the stage has left" do
    token = Grants.grant({:run, "r-1", "e-1"})
    ceilings = Grants.ceilings(:run)

    for _call <- 1..ceilings["check"], do: :ok = Grants.spend(token, "check")
    for _call <- 1..ceilings["test"], do: :ok = Grants.spend(token, "test")
    :ok = Grants.spend(token, "compile")

    assert {:over, ceiling, left} = Grants.spend(token, "check")
    assert ceiling == ceilings["check"]
    assert left["compile"] == ceilings["compile"] - 1
    refute Map.has_key?(left, "test")
    refute Map.has_key?(left, "check")
  end
end
