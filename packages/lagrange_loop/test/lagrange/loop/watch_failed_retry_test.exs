defmodule Lagrange.Loop.WatchFailedRetryTest do
  # protects: coding-loop/FR-665 a change whose loop failed starts again once
  # its base moved or some hours after the failure, a bounded number of times
  # in a row, then asks a person once.
  @moduledoc """
  On dev1 on 2026-11-21 RESHER changes whose loops failed on host faults
  (a slot `_build` another account owned, a start from a deleted branch)
  stayed out of the watch's starts until a person ran them by hand.
  """
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, Inbox}
  alias Lagrange.Loop.Store.{Event, Loop}
  alias Lagrange.Loop.Worktree

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})}

  defp move_main!(root) do
    write!(root, "lib/fix.ex", "fix #{System.unique_integer([:positive])}")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move main"])
  end

  # A code loop of `change` started at main's head that failed on its own crash.
  defp failed!(root, change \\ "c") do
    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", commit: commit},
        action: :start
      )

    data = %{"class" => "change", "error" => "** (KeyError) key :lot not found"}

    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, change: change, kind: "crashed", data: data},
      action: :record
    )

    Ash.update!(loop, %{outcome: :failed}, action: :finish)
  end

  defp branch!(root, loop) do
    branch = Worktree.branch("c", String.slice(loop.id, 0, 8))
    git!(root, ["branch", branch, loop.commit])
    branch
  end

  defp hours_after(loop, hours), do: DateTime.add(loop.inserted_at, hours * 3600)

  defp wait(decision, id), do: decision.waiting |> List.keyfind(id, 0) |> elem(1)

  defp failed_items(root), do: for(i <- Inbox.items(root), i.kind == "failed", do: i)

  @tag scenario: "coding-loop/FR-665/S1"
  test "a moved base starts the failed change again from its branch", %{dir: dir} do
    root = repo!(dir, @one)
    loop = failed!(root)
    branch = branch!(root, loop)
    move_main!(root)

    assert tick(root, now: hours_after(loop, 1)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => branch}
  end

  @tag scenario: "coding-loop/FR-665/S2"
  test "on an unmoved base the change waits, then starts after the hours", %{dir: dir} do
    root = repo!(dir, @one)
    loop = failed!(root)

    decision = tick(root, now: hours_after(loop, 1))
    assert decision.start == []
    refute_received {:started, _, _, _}
    assert wait(decision, "c") =~ "ended failed at "
    assert wait(decision, "c") =~ "retries when main moves past"
    assert wait(decision, "c") =~ "(retry 1 of 2)"

    assert tick(root, now: hours_after(loop, 7)).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-665/S3"
  test "retries used up ask a person once, then start on a moved base", %{dir: dir} do
    root = repo!(dir, @one, config: "[health: [failed_retries: 1]]")
    failed!(root)
    newest = failed!(root)
    branch = branch!(root, newest)

    for _ <- 1..2 do
      decision = tick(root, now: hours_after(newest, 8))
      assert decision.start == []
      assert wait(decision, "c") =~ "mix lagrange.loop resume --change c hands it back"
    end

    refute_received {:started, _, _, _}
    assert [item] = failed_items(root)
    assert item.key == "failed:c:#{newest.id}"
    assert item.addressee == "person"
    assert item.reason =~ "--from #{String.slice(newest.id, 0, 8)}"

    move_main!(root)
    assert tick(root, now: hours_after(newest, 8)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => branch}
  end

  @tag scenario: "coding-loop/FR-665/S3"
  test "no retries keeps a failed change for a person until the base moves", %{dir: dir} do
    root = repo!(dir, @one, config: "[health: [failed_retries: 0]]")
    loop = failed!(root)

    assert tick(root, now: hours_after(loop, 8)).start == []
    assert [_item] = failed_items(root)

    move_main!(root)
    assert tick(root, now: hours_after(loop, 8)).start == [["c"]]
  end

  test "the retry settings default to two tries after six hours" do
    health = Config.validate([])[:health]
    assert health[:failed_retries] == 2
    assert health[:failed_retry_hours] == 6

    for key <- [:failed_retries, :failed_retry_hours] do
      assert_raise ArgumentError, ~r/#{key}/, fn -> Config.validate(health: [{key, -1}]) end
      assert_raise ArgumentError, ~r/#{key}/, fn -> Config.validate(health: [{key, nil}]) end
    end
  end
end
