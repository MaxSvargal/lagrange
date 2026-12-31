# protects: coding-loop/FR-2261 gc ends a loop row whose runner is gone and
# that holds no lease; plain ExUnit because it runs the gc command over git
# worktrees and store rows
defmodule Lagrange.Loop.GcCloseTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  require Ash.Query

  alias Lagrange.Loop.Store.{Lease, Loop}

  defp loop!(root, change, owner) do
    Ash.create!(
      Loop,
      %{repo_root: root, changes: [change], base: "main", kind: "code", owner: owner},
      action: :start
    )
  end

  defp gc(root), do: capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(["gc"], root: root) end)

  @tag scenario: "coding-loop/FR-2261/S1"
  test "a loop whose runner is gone and that holds no lease ends failed; a leased one stays",
       %{dir: dir} do
    root = repo!(dir, %{})
    gone = loop!(root, "e", "999999")

    Lease
    |> Ash.Query.filter(loop_id == ^gone.id)
    |> Ash.read!()
    |> Enum.each(&Ash.destroy!(&1, action: :give_back))

    leased = loop!(root, "f", "999998")

    live = loop!(root, "g", System.pid())

    out = gc(root)

    assert out =~ "closed: loop #{gone.id}"
    assert out =~ "interrupted: loop #{leased.id}"
    assert %{outcome: :failed, finished_at: %DateTime{}} = Ash.get!(Loop, gone.id)

    assert [%{data: %{"by" => "gc", "owner" => "999999", "reason" => reason}}] =
             events(gone, "orphaned")

    assert reason =~ "its owner is gone"
    assert %{outcome: nil} = Ash.get!(Loop, leased.id)
    assert %{outcome: nil} = Ash.get!(Loop, live.id)
  end
end
