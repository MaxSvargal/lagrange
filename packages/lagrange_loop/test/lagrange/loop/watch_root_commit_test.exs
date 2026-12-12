# protects: coding-loop/FR-2768 hold, unhold and approve refuse to commit in a watch's repository root, and in a
# checkout whose mark cannot be read, naming the work checkout pushed to the mirror; an unmarked checkout commits
defmodule Lagrange.Loop.WatchRootCommitTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{FileHold, Watch}

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])

  @tag scenario: "coding-loop/FR-2768/S1"
  test "hold, unhold and approve refuse in a watch's repository root and commit nothing", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => planned("status: approved\nhold: owner review\n")})
    :ok = Watch.mark_root(root)
    before = head(root)

    assert {:error, held} = FileHold.hold(root, "c", "x", actor: :person)
    assert held =~ "#{root} is the repository root of a loop's watch"
    assert held =~ "belongs in a work checkout pushed to the mirror"
    assert {:error, lifted} = FileHold.unhold(root, "c", actor: :person)
    assert lifted =~ "the commit lifting the hold belongs in a work checkout"

    error =
      assert_raise Mix.Error, fn ->
        ExUnit.CaptureIO.capture_io(fn ->
          Mix.Tasks.Lagrange.Loop.command(["approve", "c"], root: root)
        end)
      end

    assert error.message =~ "the approval commit belongs in a work checkout pushed to the mirror"
    assert head(root) == before
    assert git!(root, ["status", "--porcelain"]) == ""
  end

  @tag scenario: "coding-loop/FR-2768/S2"
  test "a mark that cannot be read refuses, an unmarked checkout commits", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    git!(root, ["config", "lagrange.watchRoot", "maybe"])
    before = head(root)

    assert {:error, reason} = FileHold.hold(root, "c", "x", actor: :person)
    assert reason =~ "cannot read lagrange.watchRoot"
    assert head(root) == before

    git!(root, ["config", "--unset", "lagrange.watchRoot"])
    assert {:ok, _} = FileHold.hold(root, "c", "x", actor: :person)
  end
end
