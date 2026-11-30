defmodule Gatehouse.OpenSpec.LandMainCulpritTest do
  # protects: coding-loop/FR-1969 - a red main names its batch and opens a fix-forward item
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Land.{Main, Train}

  defp row(branch, merge, batch \\ nil) do
    %{"outcome" => "landed", "branch" => branch, "merge" => merge}
    |> then(&if(batch, do: Map.put(&1, "batch", batch), else: &1))
  end

  # A scripted runner of the failing tests alone: red from `from` on, in
  # landing order, and a log of every sha it ran on.
  defp runner(order, from) do
    {:ok, ran} = Agent.start_link(fn -> [] end)
    red = order |> Enum.drop_while(&(&1 != from)) |> MapSet.new()

    run = fn sha, tests ->
      Agent.update(ran, &[{sha, tests} | &1])
      if sha in red, do: :red, else: :green
    end

    {run, fn -> ran |> Agent.get(& &1) |> Enum.reverse() |> Enum.map(&elem(&1, 0)) end}
  end

  defp red(sha, tests),
    do: %{
      "sha" => sha,
      "state" => "red",
      "steps" => ["test"],
      "tests" => tests,
      "log" => "p.log",
      "green_sha" => "m0"
    }

  @tag scenario: "coding-loop/FR-1969/S1"
  test "one batch of one entry is the culprit at once" do
    rows = [row("lane/z", "m0"), row("lane/a", "m1")]
    record = red("m1", ["t1"])
    {run, ran} = runner(~w(m0 m1), "m1")

    assert [[%{"branch" => "lane/a"}]] = Main.suspects(rows, record)

    assert {:culprit, %{"branch" => "lane/a"}} =
             Main.culprit(Main.suspects(rows, record), record, run)

    assert ran.() == []

    assert %{
             key: "fixforward:lagrange:lane/a",
             tests: ["t1"],
             steps: ["test"],
             log: "p.log"
           } = Main.fixforward("lagrange", %{"branch" => "lane/a"}, record)
  end

  @tag scenario: "coding-loop/FR-1969/S2"
  test "the first red landed main names its batch" do
    rows = [
      row("lane/z", "m0"),
      row("lane/b1", "m1", "B1"),
      row("lane/b2", "m2", "B2"),
      row("lane/b3", "m3", "B3")
    ]

    record = red("m3", ["t1"])
    {run, ran} = runner(~w(m0 m1 m2 m3), "m2")

    assert {:culprit, %{"branch" => "lane/b2"}} =
             Main.culprit(Main.suspects(rows, record), record, run)

    assert ran.() == ~w(m1 m2)
  end

  test "a batch of several entries is split over its entries' mains" do
    rows = [
      row("lane/z", "m0"),
      row("lane/p", "p1", "B"),
      row("lane/q", "p2", "B"),
      row("lane/r", "p3", "B"),
      row("lane/s", "p4", "B")
    ]

    record = red("p4", ["t1"])
    {run, ran} = runner(~w(m0 p1 p2 p3 p4), "p3")

    assert [batch] = Main.suspects(rows, record)
    assert length(batch) == 4
    assert {:culprit, %{"branch" => "lane/r"}} = Main.culprit([batch], record, run)
    refute "p4" in ran.()
  end

  test "rows before the last green are no suspects, and a missing green takes them all" do
    rows = [row("lane/x", "mx"), row("lane/z", "m0"), row("lane/a", "m1")]
    assert [[%{"branch" => "lane/a"}]] = Main.suspects(rows, red("m1", []))

    assert [[_], [_], [_]] = Main.suspects(rows, %{red("m1", []) | "green_sha" => nil})
  end

  @tag scenario: "coding-loop/FR-1969/S3"
  test "landing goes on while main is red" do
    {:ok, log} = Agent.start_link(fn -> [] end)
    queue = [%{"branch" => "lane/c", "head" => "hc", "queued" => "2026-11-30T10:00:00Z"}]

    result =
      Train.drain(queue, Train.settings(base_red: :land, prove: :after),
        prove: fn _train -> :green end,
        land: fn train -> Agent.update(log, &[{:land, train} | &1]) end,
        after: fn train -> Agent.update(log, &[{:after, train} | &1]) end
      )

    assert [%{"branch" => "lane/c"}] = result.landed
    assert result.held == []
    assert [:land, :after] = log |> Agent.get(& &1) |> Enum.reverse() |> Enum.map(&elem(&1, 0))
  end
end
