defmodule Lagrange.Loop.LiveLoopTest do
  # protects: coding-loop/FR-294 a loop moves only through the allowed
  # states, a refused move is an error the caller handles, and a row with
  # no outcome reads as running.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Log
  alias Lagrange.Loop.Store.Loop
  alias Lagrange.Loop.Watch

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})}

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  # The outcome column as the database holds it, not as the action returned it.
  defp stored_outcome(loop) do
    %{rows: [[outcome]]} =
      Lagrange.Loop.Repo.query!("SELECT outcome FROM loops WHERE id = $1", [
        Ecto.UUID.dump!(loop.id)
      ])

    outcome
  end

  @tag scenario: "coding-loop/FR-294/S1"
  test "a finished loop is not finished again", %{dir: dir} do
    root = repo!(dir, @one)
    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    loop = opts[:loop]

    # The unit's process is gone: the watch's orphan check finishes A `failed`.
    Ash.update!(loop, %{owner: dead_pid()}, action: :place)
    tick(root)
    assert stored_outcome(loop) == "failed"
    assert [_] = events(loop, "orphaned")

    # The crash handler of the same loop finishes it `failed` again.
    Watch.run_started(root, loop.id, runner: fn _, _, _, _ -> raise "boom" end)
    assert [_] = events(loop, "crashed")

    assert stored_outcome(loop) == "failed"
    assert [refused] = events(loop, "transition_refused")
    assert refused.data["loop"] == loop.id
    assert refused.data["from"] == "failed"
    assert refused.data["to"] == "failed"
    assert refused.data["action"] == "finish"

    assert {:error, %Ash.Error.Invalid{} = error} =
             Ash.update(Ash.get!(Loop, loop.id), %{outcome: :failed}, action: :finish)

    assert Exception.message(error) =~ "from failed to failed"
    assert stored_outcome(loop) == "failed"
    assert length(events(loop, "transition_refused")) == 2
  end

  @tag scenario: "coding-loop/FR-294/S2"
  test "an old row reads as running", %{dir: dir} do
    root = repo!(dir, @one)

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: dead_pid()},
        action: :start
      )

    assert stored_outcome(loop) == nil

    live = Loop |> Ash.Query.for_read(:live, %{repo_root: root}) |> Ash.read!()
    assert Enum.map(live, & &1.id) == [loop.id]

    {:ok, log} = Log.text(root, String.slice(loop.id, 0, 8))
    assert log =~ ~r/^loop \S+ c: running$/m
    assert stored_outcome(loop) == nil
  end
end
