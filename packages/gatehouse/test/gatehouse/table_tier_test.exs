defmodule Gatehouse.TableTierTest do
  @moduledoc """
  `testing/FR-1292`: `mix gatehouse.table` prints each cheap step with its
  tier and its median over its last 20 ledger rows, and warns naming a
  cheap step whose median exceeds the 45 s bound.
  """
  # protects: testing/FR-1292/S4, a cheap step that grew past the bound and stays in the tier unnamed
  use ExUnit.Case, async: true

  alias Gatehouse.{Catches, GitFixture, Step, Table}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp step(name, opts \\ []),
    do: struct!(Step, [name: name, fix: {:edit, "x"}, run: fn _ -> :ok end] ++ opts)

  # A ledger of `{step, seconds}` rows, oldest first.
  defp ledger(dir, rows) do
    File.mkdir_p!(dir)
    GitFixture.repo!(dir, %{"a.txt" => "a\n"})

    lines =
      for {name, seconds} <- rows do
        Enum.join(["2026-11-18T00:00:00Z", "precommit", name, "ok", seconds, "abc"], "\t") <>
          "\n"
      end

    path = Catches.path(dir)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, lines)
    dir
  end

  defp text(dir) do
    lists = %{precommit: [step("compile"), step("a", tier: :cheap), step("slow")]}
    Table.tiers(lists, Catches.medians(dir))
  end

  @tag scenario: "testing/FR-1292/S4"
  test "testing/FR-1292/S4 a cheap step that grew past the bound is named", %{tmp_dir: dir} do
    rows = for(_ <- 1..5, do: {"a", "1.0"}) ++ for(_ <- 1..20, do: {"a", "60.0"})
    text = text(ledger(dir, rows ++ [{"slow", "900.0"}]))

    assert text =~ "| precommit | `a` | cheap | 60.0 s |"
    refute text =~ "`slow`"

    assert text =~
             "warning: cheap step `a` has a median of 60.0 s over its last 20 ledger rows, over the 45 s bound"
  end

  @tag scenario: "testing/FR-1292/S4"
  test "one outlier among short rows warns of nothing, nor does a median under the bound", %{
    tmp_dir: dir
  } do
    rows = [{"a", "900.0"} | for(_ <- 1..19, do: {"a", "2.0"})]
    text = text(ledger(Path.join(dir, "outlier"), rows))
    assert text =~ "| precommit | `a` | cheap | 2.0 s |"
    refute text =~ "warning"

    text = text(ledger(Path.join(dir, "under"), for(_ <- 1..20, do: {"a", "40.0"})))
    assert text =~ "| precommit | `a` | cheap | 40.0 s |"
    refute text =~ "warning"
  end

  test "a gate with no cheap step prints no tier, and an unmeasured cheap step has no median", %{
    tmp_dir: dir
  } do
    dir = ledger(dir, [])
    assert Table.tiers(%{precommit: [step("slow")]}, Catches.medians(dir)) == ""
    assert text(dir) =~ "| precommit | `a` | cheap | not measured |"
  end
end
