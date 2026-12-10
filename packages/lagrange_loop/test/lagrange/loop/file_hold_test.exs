# protects: coding-loop/FR-427 a hold: in a change's metadata keeps the loop off it; coding-loop/FR-428 a file hold and a database hold stand side by side
defmodule Lagrange.Loop.FileHoldTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Claims, Inbox, Status, Stop}
  alias Lagrange.Loop.Store.Hold
  alias Lagrange.Loop.Stand.ScriptedAgent

  @held "status: approved\nhold: waiting for the owner's review\n"

  defp held_repo(dir), do: repo!(dir, %{"c" => planned(@held)})

  defp started?(change) do
    receive do
      {:started, _kind, changes, _opts} -> change in changes or started?(change)
    after
      0 -> false
    end
  end

  defp change_holds(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.read!()
    |> Enum.filter(&(&1.repo_root == root and &1.target == "change:c"))
  end

  defp unhold!(root) do
    write!(root, "openspec/changes/c/.openspec.yaml", "status: approved\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Lift the hold on c"])
  end

  defp loop!(root, args),
    do: ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, root: root) end)

  @tag scenario: "coding-loop/FR-427/S1"
  test "coding-loop/FR-427/S1 a held change does not start", %{dir: dir} do
    root = held_repo(dir)
    sha8 = String.slice(git!(root, ["rev-parse", "main"]), 0, 8)

    tick(root)
    tick(root)

    refute started?("c")
    refute Map.has_key?(Claims.read(root), "c")
    assert [hold] = change_holds(root)
    assert hold.by == "file"

    report = Status.report(root)
    assert report =~ "waiting for the owner's review"
    assert report =~ "file at #{sha8}"
    assert report =~ "hold_by person"
    assert report =~ "commit removing `hold:`"
  end

  @tag scenario: "coding-loop/FR-427/S2"
  test "coding-loop/FR-427/S2 a running loop stops at its next turn", %{dir: dir} do
    root =
      repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 One", "1.2 Two"])})})

    claims = Claims.read(root)

    hold_during_turn = fn _request ->
      write!(root, "openspec/changes/c/.openspec.yaml", @held)
      git!(root, ["add", "-A"])
      git!(root, ["commit", "-q", "-m", "Hold c"])
      tick(root)
    end

    {{:ok, :stopped, loop}, script} =
      ExUnit.CaptureIO.with_io(fn ->
        run_loop(root, ["c"], [
          %{run: hold_during_turn, write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "b"}}
        ])
      end)
      |> elem(0)

    assert [%{write: %{"lib/b.ex" => "b"}}] = ScriptedAgent.left(script)
    assert [run] = runs(loop)
    assert run.state == :converged
    head = git!(loop.worktree, ["rev-parse", "HEAD"])
    assert git!(loop.worktree, ["show", "HEAD:lib/a.ex"]) == "a"
    assert git!(loop.worktree, ["status", "--porcelain"]) == ""
    assert [ended] = events(loop, "loop_ended")
    assert ended.data["outcome"] in [:stopped, "stopped"]
    assert ended.data["by"] == "file"
    assert ended.data["reason"] =~ "waiting for the owner's review"
    assert git!(loop.worktree, ["rev-parse", "HEAD"]) == head
    assert Claims.read(root) == claims
  end

  @tag scenario: "coding-loop/FR-427/S3"
  test "coding-loop/FR-427/S3 a commit lifts the hold", %{dir: dir} do
    root = held_repo(dir)
    tick(root)
    refute started?("c")

    unhold!(root)
    tick(root)

    assert started?("c")
    assert change_holds(root) == []
    refute Status.report(root) =~ "change:c:"
  end

  @tag scenario: "coding-loop/FR-427/S4"
  test "coding-loop/FR-427/S4 the orchestrator's run is refused naming the hold", %{dir: dir} do
    root = held_repo(dir)
    tick(root)

    error =
      assert_raise Mix.Error, fn -> loop!(root, ["run", "c", "--by", "orchestrator"]) end

    assert error.message =~ "c is held by its file: waiting for the owner's review"
    refute started?("c")
  end

  @tag scenario: "coding-loop/FR-428/S1"
  test "coding-loop/FR-428/S1 both holds, lifted one at a time", %{dir: dir} do
    root = held_repo(dir)
    tick(root)
    {:ok, []} = Stop.pause_change(root, "c", by: "orchestrator", reason: "worked locally")

    report = Status.report(root)
    assert report =~ "set by file: waiting for the owner's review"
    assert report =~ "set by orchestrator: paused: worked locally"
    assert report =~ "source database"

    out = loop!(root, ["resume", "--change", "c", "--by", "orchestrator"])
    assert out =~ "lifted 1 hold(s) of change c"
    assert out =~ "c stays held by its file"
    tick(root)
    refute started?("c")
    assert [%{by: "file"}] = change_holds(root)

    unhold!(root)
    tick(root)
    assert started?("c")
  end

  @tag scenario: "coding-loop/FR-428/S2"
  test "coding-loop/FR-428/S2 a database hold alone names its source", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {:ok, []} = Stop.pause_change(root, "c", by: "orchestrator", reason: "worked locally")

    assert [line] =
             root |> Status.report() |> String.split("\n") |> Enum.filter(&(&1 =~ "change:c:"))

    assert line =~ "set by orchestrator"
    assert line =~ "resume --change c"
    assert line =~ "source database"
    assert line =~ "placed"
  end

  @tag scenario: "verification/FR-1271/S1"
  test "verification/FR-1271/S1 the watch holds a change with an unknown key and asks once",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\nhlod: owner review\n")})

    tick(root)
    tick(root)

    refute started?("c")
    assert [item] = Enum.filter(Inbox.items(root), &(&1.key == "metadata:c"))
    assert item.reason =~ "hlod"
  end
end
