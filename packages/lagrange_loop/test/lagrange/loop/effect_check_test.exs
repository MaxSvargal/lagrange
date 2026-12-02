# protects: coding-loop/FR-1626 the watch checks a landed change's effect at
# its due time, once, and names a miss.
defmodule Lagrange.Loop.EffectCheckTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.{EffectCheck, Inbox}
  alias Lagrange.Loop.Store.Event

  @landed ~U[2026-12-01 10:00:00Z]

  defp product!(dir, metric, source) do
    effect =
      ~s|{metric: #{metric}, op: "<", value: 30, after: "2h", source: "#{source}"}|

    repo!(dir, %{"plan" => %{meta: "metric: #{metric} lower\neffect: #{effect}\n"}})
  end

  # The land log of `root` holding the landing of `plan` at `@landed`, its
  # branch queued `lead_minutes` before.
  defp landed!(root, lead_minutes) do
    Store.log(Store.dir(root), %{
      "branch" => "loop/plan",
      "change" => "plan",
      "outcome" => "landed",
      "merge" => commit(root, "main"),
      "time" => DateTime.to_iso8601(@landed),
      "lead_s" => lead_minutes * 60
    })
  end

  defp at(hours), do: DateTime.add(@landed, hours * 3600, :second)

  defp effect_rows(root),
    do:
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "effect")
      |> Ash.read!()

  defp items(root),
    do: root |> Inbox.items() |> Enum.filter(&String.starts_with?(&1.key || "", "effect:"))

  @tag scenario: "coding-loop/FR-1626/S1"
  test "a met effect is recorded at its due time and opens nothing", %{dir: dir} do
    root = product!(dir, "train_minutes", "land_log:train_minutes")
    landed!(root, 25)

    assert EffectCheck.tick(root, nil, now: at(1)) == []
    assert effect_rows(root) == []

    assert [%{change: "plan", outcome: "met", read: 25.0}] =
             EffectCheck.tick(root, nil, now: at(2))

    assert [row] = effect_rows(root)
    assert row.data["outcome"] == "met"
    assert row.data["read"] == 25.0
    assert row.data["expected"] == "< 30"
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-1626/S2"
  test "a missed effect is checked once and opens one item naming both values", %{dir: dir} do
    root = product!(dir, "train_minutes", "land_log:train_minutes")
    landed!(root, 41)

    assert [%{outcome: "missed", read: 41.0}] = EffectCheck.tick(root, nil, now: at(3))
    assert EffectCheck.tick(root, nil, now: at(4)) == []

    assert [row] = effect_rows(root)
    assert row.data["outcome"] == "missed"
    assert row.data["read"] == 41.0

    assert [item] = items(root)
    assert item.key == "effect:plan"
    assert item.reason =~ "< 30"
    assert item.reason =~ "41"
  end

  @tag scenario: "coding-loop/FR-1626/S3"
  test "a source command that exits non-zero is unmeasured and opens one item", %{dir: dir} do
    root = product!(dir, "free_mem", "command:free_mem")
    landed!(root, 10)
    commands = [free_mem: ["sh", "-c", "echo 12; exit 3"]]

    assert [%{outcome: "unmeasured", read: nil}] =
             EffectCheck.tick(root, nil, now: at(2), commands: commands)

    assert [row] = effect_rows(root)
    assert row.data["outcome"] == "unmeasured"
    assert row.data["reason"] =~ "exited 3"

    assert [item] = items(root)
    assert item.key == "effect:plan"
    assert item.reason =~ "exited 3"
  end

  test "a declared command's printed number is the value read", %{dir: dir} do
    root = product!(dir, "free_mem", "command:free_mem")
    landed!(root, 10)
    commands = [free_mem: ["sh", "-c", "echo 12"]]

    assert [%{outcome: "met", read: 12}] =
             EffectCheck.tick(root, nil, now: at(2), commands: commands)

    assert items(root) == []
  end
end
