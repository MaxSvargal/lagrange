defmodule Lagrange.Loop.PriorityOnBaseTest do
  # protects: coding-loop/FR-802 a priority commit lands on the base the
  # watch reads, published to origin with a lease, whatever HEAD is.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Steer, Watch}

  defp fixture(dir) do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    root = File.cd!(root, fn -> File.cwd!() end)
    origin = Path.join(dir, "origin.git")
    git!(dir, ["clone", "-q", "--bare", root, origin])
    git!(root, ["remote", "add", "origin", origin])
    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["branch", "-q", "--set-upstream-to=origin/main", "main"])
    write!(root, "lib/more.ex", "defmodule More do\nend\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "More"])
    git!(root, ["push", "-q", "origin", "main"])
    {root, origin}
  end

  defp worktrees(root),
    do: root |> git!(["worktree", "list"]) |> String.split("\n", trim: true) |> length()

  @tag scenario: "coding-loop/FR-802/S1"
  test "a detached checkout does not strand a priority", %{dir: dir} do
    {root, origin} = fixture(dir)
    git!(root, ["checkout", "-q", "--detach", "main~1"])
    head = git!(root, ["rev-parse", "HEAD"])

    assert {:ok, :applied, _row} = Steer.priority(root, "c", 1)

    assert git!(origin, ["show", "main:openspec/changes/c/.openspec.yaml"]) =~
             "priority: 1"

    assert git!(root, ["show", "main:openspec/changes/c/.openspec.yaml"]) =~ "priority: 1"
    assert git!(root, ["rev-parse", "main"]) == git!(origin, ["rev-parse", "main"])
    assert git!(root, ["rev-parse", "HEAD"]) == head
    assert worktrees(root) == 1

    view =
      Watch.view(root, git!(root, ["rev-parse", "main"]), worktrees: Path.join(dir, "worktrees"))

    rows = Watch.read(view, Gatehouse.OpenSpec.settings(view))
    assert %{priority: 1} = Enum.find(rows, &(&1.id == "c"))
  end

  @tag scenario: "coding-loop/FR-802/S2"
  test "a moved origin refuses the publish", %{dir: dir} do
    {root, origin} = fixture(dir)
    other = Path.join(dir, "other")
    git!(dir, ["clone", "-q", origin, other])
    git!(other, ["config", "user.email", "other@example.com"])
    git!(other, ["config", "user.name", "Other"])
    git!(other, ["config", "commit.gpgsign", "false"])
    write!(other, "openspec/changes/d/.openspec.yaml", "schema: lagrange\npriority: 3\n")
    git!(other, ["commit", "-q", "-am", "Set the priority of d to 3"])
    git!(other, ["push", "-q", "origin", "main"])
    moved = git!(origin, ["rev-parse", "main"])
    local = git!(root, ["rev-parse", "main"])

    assert {:error, reason} = Steer.priority(root, "c", 1)
    assert reason =~ "refused"
    assert git!(root, ["rev-parse", "main"]) == local
    assert git!(origin, ["rev-parse", "main"]) == moved
    assert worktrees(root) == 1

    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["merge", "-q", "--ff-only", "origin/main"])

    assert {:ok, :applied, %{value: "c 1, d 3"}} = Steer.priority(root, "c", 1)
  end
end
