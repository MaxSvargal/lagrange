defmodule Gatehouse.OpenSpec.LandTrainSplitTest do
  # protects: coding-loop/FR-850 - a red train is split until its culprit is held;
  # coding-loop/FR-10026 - a red base holds no train by default
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Land.{Split, Train}

  defp entry(name, at, extra \\ %{}) do
    Map.merge(
      %{
        "branch" => "lane/" <> name,
        "head" => "h-" <> name,
        "queued" => ~U[2026-11-26 10:00:00Z] |> DateTime.add(at) |> DateTime.to_iso8601()
      },
      extra
    )
  end

  defp names(entries), do: Enum.map(entries, &String.replace_prefix(&1["branch"], "lane/", ""))

  # A gate host for the test: a train is red at `step` when it holds a
  # culprit, and every proof is recorded with the names it held.
  defp host(culprits, step, base_red \\ []) do
    {:ok, log} = Agent.start_link(fn -> [] end)

    prove = fn entries ->
      Agent.update(log, &[names(entries) | &1])

      cond do
        base_red != [] ->
          {:red, %{"step" => hd(base_red), "base_red" => base_red, "log" => "p.log"}}

        Enum.any?(names(entries), &(&1 in culprits)) ->
          {:red, %{"step" => step, "log" => "p.log"}}

        true ->
          :green
      end
    end

    {log, prove}
  end

  defp proofs(log), do: log |> Agent.get(& &1) |> Enum.reverse()

  defp settings(max), do: Train.settings(max_lanes: max)

  @tag scenario: "coding-loop/FR-850/S6"
  test "a red train is split until its culprit is held, the smaller and older half first" do
    queue = for {n, i} <- Enum.with_index(~w(a b c d)), do: entry(n, i)
    late = entry("e", 100)
    {log, prove} = host(["c"], "sobelow")

    result =
      Train.drain(queue, settings(4),
        prove: prove,
        land: fn _ -> :ok end,
        arrivals: %{1 => [late]}
      )

    assert proofs(log) == [~w(a b c d), ~w(a b), ~w(c d), ~w(c), ~w(d), ~w(e)]
    assert names(result.landed) == ~w(a b d e)

    assert [%{entry: %{"branch" => "lane/c"}, why: %{"step" => "sobelow", "log" => "p.log"}}] =
             result.held

    assert result.proofs == 6
  end

  @tag scenario: "coding-loop/FR-850/S7"
  test "an environment red reruns the same train once, then holds every entry with the cause" do
    queue = [entry("a", 0), entry("b", 1)]
    {log, prove} = host([], "deps.audit", ["deps.audit"])

    result =
      Train.drain(queue, Train.settings(max_lanes: 3, base_red: :rerun),
        prove: prove,
        land: fn _ -> :ok end
      )

    assert proofs(log) == [~w(a b), ~w(a b)]
    assert result.landed == []
    assert names(Enum.map(result.held, & &1.entry)) == ~w(a b)
    assert Enum.all?(result.held, &(&1.why["cause"] == "base"))
  end

  @tag scenario: "coding-loop/FR-10026/S3"
  test "by default a train red only where its base is red lands" do
    queue = [entry("a", 0), entry("b", 1)]
    {_log, prove} = host([], "deps.audit", ["deps.audit"])

    result = Train.drain(queue, settings(3), prove: prove, land: fn _ -> :ok end)

    assert names(result.landed) == ~w(a b)
    assert result.held == []
  end

  test "a refusal at the door ends the drain with the train back in the queue at its place" do
    queue = for {n, i} <- Enum.with_index(~w(a b c d)), do: entry(n, i)
    prove = fn _ -> {:red, %{"step" => "door", "door" => true}} end

    result = Train.drain(queue, settings(2), prove: prove, land: fn _ -> :ok end)

    assert result.proofs == 1
    assert result.held == [] and result.landed == []
    assert result.queued == queue
  end

  @tag scenario: "coding-loop/FR-850/S8"
  test "nine lanes with one culprit land eight in seven proofs" do
    queue = for {n, i} <- Enum.with_index(~w(l1 l2 l3 l4 l5 l6 l7 l8 l9)), do: entry(n, i)
    {log, prove} = host(["l6"], "affected")

    result = Train.drain(queue, settings(3), prove: prove, land: fn _ -> :ok end)

    assert proofs(log) == [
             ~w(l1 l2 l3),
             ~w(l4 l5 l6),
             ~w(l4),
             ~w(l5 l6),
             ~w(l5),
             ~w(l6),
             ~w(l7 l8 l9)
           ]

    assert length(result.landed) == 8

    assert [%{entry: %{"branch" => "lane/l6"}, why: %{"step" => "affected", "log" => "p.log"}}] =
             result.held

    assert result.proofs == 7
  end

  @tag scenario: "coding-loop/FR-850/S9"
  test "a culprit red alone twice at one head is not formed again, naming both logs" do
    bad = entry("bad", 0)

    alone =
      Enum.reduce(1..2, [], fn i, alone ->
        {:hold, _entry, record} =
          Split.red([bad], %{"step" => "affected", "log" => "r#{i}.log"}, 0)

        [record | alone]
      end)

    assert {[], [{^bad, logs}]} = Split.refused([bad], alone)
    assert Enum.sort(logs) == ~w(r1.log r2.log)

    {log, prove} = host([], "affected")
    result = Train.drain([bad], settings(3), prove: prove, land: fn _ -> :ok end, alone: alone)
    assert proofs(log) == []

    assert [%{entry: ^bad, why: %{"step" => "formed", "logs" => ["r2.log", "r1.log"]}}] =
             result.held

    assert {[%{"head" => "h-new"}], []} = Split.refused([%{bad | "head" => "h-new"}], alone)
    assert {[^bad], []} = Split.refused([bad], Enum.take(alone, 1))
  end

  test "the plan of a red train" do
    four = for {n, i} <- Enum.with_index(~w(a b c d e)), do: entry(n, i)
    assert {:split, [h1, h2]} = Split.red(four, %{"step" => "affected"}, 0)
    assert {names(h1), names(h2)} == {~w(a b), ~w(c d e)}

    assert {:rerun, ^four} = Split.red(four, %{"step" => "x", "overload" => true}, 0)
    assert {:requeue, ^four} = Split.red(four, %{"step" => "x", "door" => true}, 1)
    assert {:rerun, _} = Split.red(four, %{"step" => "x", "exit" => 137}, 0)
    assert {:hold_all, "overload"} = Split.red(four, %{"step" => "x", "overload" => true}, 1)

    groups = [[entry("x", 5), entry("y", 6)], [entry("z", 9)], [entry("w", 1)]]
    assert {[%{"branch" => "lane/w"}], [_, _]} = Split.next_group(groups)
    assert Split.next_group([]) == nil
  end
end
