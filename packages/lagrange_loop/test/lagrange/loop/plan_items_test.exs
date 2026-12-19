# protects: coding-loop/FR-876 a plan item is a loop record that names its start
defmodule Lagrange.Loop.PlanItemsTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Orchestrator

  defp fixture(dir) do
    root =
      repo!(dir, %{
        "alpha-change" => %{meta: "status: approved\n", tasks: tasks(["1.1 One"])},
        "drafty" => %{meta: "status: draft\n", tasks: tasks(["1.1 One"])}
      })

    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp refused!(root, args) do
    File.cd!(root, fn ->
      assert_raise Mix.Error, fn ->
        capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      end
    end)
  end

  @tag scenario: "coding-loop/FR-876/S1"
  test "an item names its change", %{dir: dir} do
    root = fixture(dir)

    due =
      DateTime.utc_now()
      |> DateTime.add(1, :day)
      |> DateTime.truncate(:second)
      |> DateTime.to_iso8601()

    loop!(root, ["plan", "add", "p1", "--due", due, "--starts", "alpha-change"])

    out = loop!(root, ["plan", "list"])

    [entry] = Orchestrator.list(root, kind: "plan")
    assert entry.key == "p1"
    assert entry.data["due"] == due
    assert entry.data["target"] == "change:alpha-change"
    assert out =~ "p1"
    assert out =~ "waiting"
    assert out =~ "change:alpha-change"
  end

  @tag scenario: "coding-loop/FR-876/S2"
  test "an item that names no start is refused", %{dir: dir} do
    root = fixture(dir)

    none = refused!(root, ["plan", "add", "p2", "--due", "2026-11-25T01:00:00Z"])
    assert none.message =~ "--starts"
    assert none.message =~ "--lane"
    assert none.message =~ "--bridge"

    missing =
      refused!(root, [
        "plan",
        "add",
        "p3",
        "--due",
        "2026-11-25T01:00:00Z",
        "--starts",
        "missing-change"
      ])

    assert missing.message =~ "missing-change"

    draft =
      refused!(root, ["plan", "add", "p4", "--due", "2026-11-25T01:00:00Z", "--starts", "drafty"])

    assert draft.message =~ "drafty"

    assert Orchestrator.list(root, kind: "plan") == []
  end

  @tag scenario: "coding-loop/FR-876/S2"
  test "a bad due time, lane name or empty bridge is refused", %{dir: dir} do
    root = fixture(dir)

    assert refused!(root, ["plan", "add", "p5", "--lane", "lane-a"]).message =~ "--due"

    assert refused!(root, ["plan", "add", "p5", "--due", "soon", "--lane", "lane-a"]).message =~
             "ISO 8601"

    assert refused!(root, [
             "plan",
             "add",
             "p5",
             "--due",
             "2026-11-25T01:00:00Z",
             "--lane",
             "Bad Lane"
           ]).message =~
             "lane name"

    assert refused!(root, ["plan", "add", "p5", "--due", "2026-11-25T01:00:00Z", "--bridge", " "]).message =~
             "--bridge"

    assert refused!(root, [
             "plan",
             "add",
             "p5",
             "--due",
             "2026-11-25T01:00:00Z",
             "--lane",
             "a",
             "--bridge",
             "x"
           ]).message =~ "exactly one"

    assert Orchestrator.list(root, kind: "plan") == []
  end

  test "done closes an item and list hides it", %{dir: dir} do
    root = fixture(dir)

    loop!(root, [
      "plan",
      "add",
      "p1",
      "--due",
      "2020-01-01T00:00:00Z",
      "--bridge",
      "rotate the key",
      "--retired-by",
      "alpha-change"
    ])

    assert loop!(root, ["plan", "list"]) =~ "overdue"
    loop!(root, ["plan", "done", "p1"])
    refute loop!(root, ["plan", "list"]) =~ "p1"
    assert loop!(root, ["plan", "list", "--all"]) =~ "p1"
  end

  # guards: coding-loop/FR-1898 a hand bridge names the change whose landing
  # retires it, and `plan list` flags one that outlived that change.
  @tag scenario: "coding-loop/FR-1898/S1"
  test "a bridge with no retiring change is refused", %{dir: dir} do
    root = fixture(dir)

    error =
      refused!(root, [
        "plan",
        "add",
        "p1",
        "--due",
        "2030-01-01T00:00:00Z",
        "--bridge",
        "requeue by hand"
      ])

    assert error.message =~ "--retired-by"

    missing =
      refused!(root, [
        "plan",
        "add",
        "p1",
        "--due",
        "2030-01-01T00:00:00Z",
        "--bridge",
        "requeue by hand",
        "--retired-by",
        "no-such-change"
      ])

    assert missing.message =~ "no-such-change"
    assert Orchestrator.list(root, kind: "plan") == []
  end

  @tag scenario: "coding-loop/FR-1898/S2"
  test "a bridge outliving its change is flagged", %{dir: dir} do
    root = fixture(dir)

    loop!(root, [
      "plan",
      "add",
      "p1",
      "--due",
      "2030-01-01T00:00:00Z",
      "--bridge",
      "requeue by hand",
      "--retired-by",
      "alpha-change"
    ])

    quiet = loop!(root, ["plan", "list"])
    assert quiet =~ "retired by alpha-change"
    refute quiet =~ "warning:"

    # The change is archived on the base only; the checkout still has it open.
    git!(root, ["branch", "work"])
    archive!(root, "alpha-change")
    git!(root, ["checkout", "-q", "work"])
    refute File.exists?(Path.join(root, "openspec/changes/archive/2026-01-01-alpha-change"))

    out = loop!(root, ["plan", "list"])
    assert [warning] = out |> String.split("\n") |> Enum.filter(&(&1 =~ "warning:"))
    assert warning =~ "p1"
    assert warning =~ "alpha-change"
  end
end
