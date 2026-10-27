defmodule KitTest.Examples.QueriesRepoTest do
  use KitTest.DataCase, async: true

  import LagrangeTestKit.Queries

  test "capture_queries hears the suite's own repo" do
    [sql] = capture_queries(fn -> KitTest.Repo.aggregate(KitTest.Subscriber, :count) end)

    assert sql =~ "kit_subscribers"
  end
end
