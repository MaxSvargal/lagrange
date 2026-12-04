# protects: verification/FR-1272 an agent's or the runner's diff cannot place or lift a hold
defmodule Gatehouse.OpenSpec.HoldDiffTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Status, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    config(root, [])

    change(root, "c", %{
      ".openspec.yaml" => "status: approved\nhold: x\n",
      "tasks.md" => "- [ ] 1.1 One\n- [ ] 1.2 Two {skip: y}\n"
    })

    git_init(root)
    commit(root, "base")
    git(root, ~w(checkout -q -b lane))
    :ok
  end

  defp findings(root, actor), do: Status.hold_findings(Tree.load(root), actor, "main")

  defp lift_and_tick(root) do
    put(root, "openspec/changes/c/.openspec.yaml", "status: approved\n")
    commit(root, "an agent lifts the hold")
  end

  defp drop_marker(root) do
    put(root, "openspec/changes/c/tasks.md", "- [x] 1.1 One\n- [ ] 1.2 Two\n")
    commit(root, "the runner ticks 1.1 and drops the marker")
  end

  @tag scenario: "verification/FR-1272/S1"
  test "verification/FR-1272/S1 an agent removing a hold is one finding naming unhold",
       %{tmp_dir: root} do
    lift_and_tick(root)

    assert [finding] = findings(root, :agent)
    assert finding.file == "openspec/changes/c/.openspec.yaml"
    assert finding.message =~ "hold: x"
    assert finding.message =~ "mix lagrange.loop unhold"
  end

  @tag scenario: "verification/FR-1272/S2"
  test "verification/FR-1272/S2 the runner dropping a task marker is one finding, the tick none",
       %{tmp_dir: root} do
    drop_marker(root)

    assert [finding] = findings(root, :runner)
    assert finding.file == "openspec/changes/c/tasks.md"
    assert finding.message =~ "{skip: y}"
  end

  @tag scenario: "verification/FR-1272/S3"
  test "verification/FR-1272/S3 a person's diff gets no finding from the rule", %{tmp_dir: root} do
    lift_and_tick(root)
    drop_marker(root)

    assert [_, _] = findings(root, :agent)
    assert findings(root, :person) == []
  end
end
