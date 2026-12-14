defmodule Gatehouse.OpenSpec.LandMainRecordTest do
  # protects: coding-loop/FR-1968 - a batch lands through main's own red
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Land.{Main, Train}

  defp entry(name, at) do
    %{
      "branch" => "lane/" <> name,
      "head" => "h-" <> name,
      "queued" => ~U[2026-11-30 10:00:00Z] |> DateTime.add(at) |> DateTime.to_iso8601()
    }
  end

  defp names(entries), do: Enum.map(entries, &String.replace_prefix(&1["branch"], "lane/", ""))

  defp counter do
    {:ok, n} = Agent.start_link(fn -> 0 end)
    {n, fn -> Agent.get_and_update(n, &{&1 + 1, &1 + 1}) end}
  end

  @tag scenario: "coding-loop/FR-1968/S1"
  test "a batch red only where main is red lands, marked with the record's sha" do
    verdict = %{
      "step" => "package_surface",
      "steps" => ["package_surface"],
      "base_red" => ["package_surface"],
      "base_sha" => "m0",
      "log" => "c.log"
    }

    result =
      Train.drain([entry("a", 0), entry("b", 1)], Train.settings(base_red: :land),
        prove: fn _ -> {:red, verdict} end,
        land: fn _ -> :ok end
      )

    assert names(result.landed) == ~w(a b)
    assert Enum.all?(result.landed, &(&1["base_red"] == "m0"))
    assert result.held == []
    assert result.proofs == 1
  end

  @tag scenario: "coding-loop/FR-1968/S2"
  test "a new failing test in a step main fails too is the tree's red" do
    prove = fn train ->
      if "b" in names(train) do
        {:red,
         %{
           "step" => "package_tests",
           "steps" => ["package_tests"],
           "tests" => ["t1", "t2"],
           "base_red" => ["package_tests"],
           "base_tests" => ["t1"],
           "log" => "c.log"
         }}
      else
        :green
      end
    end

    result =
      Train.drain([entry("a", 0), entry("b", 1)], Train.settings(base_red: :land),
        prove: prove,
        land: fn _ -> :ok end
      )

    assert names(result.landed) == ~w(a)
    assert [%{entry: %{"branch" => "lane/b"}}] = result.held
  end

  @tag scenario: "coding-loop/FR-1968/S3"
  test "with base_red: :rerun a base red reruns once, then holds every entry" do
    {n, next} = counter()

    prove = fn _ ->
      next.()
      {:red, %{"step" => "deps.audit", "base_red" => ["deps.audit"], "log" => "c.log"}}
    end

    result =
      Train.drain([entry("a", 0), entry("b", 1)], Train.settings(base_red: :rerun),
        prove: prove,
        land: fn _ -> :ok end
      )

    assert Agent.get(n, & &1) == 2
    assert result.landed == []
    assert Enum.all?(result.held, &(&1.why["cause"] == "base"))
  end

  test "a host cause is not a base red even under base_red: :land" do
    prove = fn _ ->
      {:red, %{"step" => "x", "base_red" => ["x"], "overload" => true, "log" => "c.log"}}
    end

    result =
      Train.drain([entry("a", 0)], Train.settings(base_red: :land),
        prove: prove,
        land: fn _ -> :ok end
      )

    assert result.landed == []
    assert [%{why: %{"cause" => "overload"}}] = result.held
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "coding-loop/FR-1968/S4"
  test "a red record opens one item, a repeat keeps it, a green one closes it", %{tmp_dir: dir} do
    red = %{"sha" => "m1", "state" => "red", "steps" => ["package_surface"], "log" => "p.log"}

    assert Main.write(dir, Map.put(red, "sha", "m0") |> Map.put("state", "green")) == :kept
    assert Main.write(dir, red) == :opened
    assert Main.write(dir, red) == :kept
    assert Main.read(dir)["green_sha"] == "m0"

    assert Main.base(Main.read(dir)) == %{
             "base_red" => ["package_surface"],
             "base_tests" => [],
             "base_sha" => "m1"
           }

    assert Main.write(dir, %{"sha" => "m2", "state" => "green"}) == :closed
    assert Main.base(Main.read(dir)) == %{}
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a first record that is red opens the item", %{tmp_dir: dir} do
    assert Main.write(dir, %{"sha" => "m1", "state" => "red", "steps" => ["test"]}) == :opened
    assert Main.read(dir)["green_sha"] == nil
  end
end
