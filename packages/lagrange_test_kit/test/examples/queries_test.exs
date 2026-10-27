defmodule KitTest.Examples.QueriesTest do
  use KitTest.Case, async: true

  import LagrangeTestKit.Queries

  defp query(sql, source \\ "kit_subscribers"),
    do:
      :telemetry.execute([:kit_test, :repo, :query], %{}, %{
        repo: KitTest.Repo,
        query: sql,
        source: source,
        params: []
      })

  test "capture_queries lists the SQL the work issued, in order" do
    assert capture_queries(fn ->
             query("SELECT 1")
             query("SELECT 2")
           end) == ["SELECT 1", "SELECT 2"]
  end

  test "a query another process issued is the test's only when from: says so" do
    work = fn -> Task.await(Task.async(fn -> query("SELECT 3") end)) end

    assert capture_queries(work) == []
    assert capture_queries(work, from: :callers) == ["SELECT 3"]
    assert capture_queries(work, from: :any) == ["SELECT 3"]
  end

  test "from: a pid reads the queries that process issued" do
    test = self()

    view =
      spawn_link(fn ->
        receive do: (:query -> query("SELECT 4"))
        send(test, :queried)
      end)

    assert capture_queries(
             fn ->
               send(view, :query)
               assert_receive :queried
             end,
             from: view
           ) == ["SELECT 4"]
  end

  test "trace_queries returns the result with each query's source" do
    {result, [%{source: "kit_subscribers", sql: "SELECT 5"}]} =
      trace_queries(fn ->
        query("SELECT 5")
        :done
      end)

    assert result == :done
  end
end
