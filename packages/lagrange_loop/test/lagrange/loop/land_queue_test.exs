# protects: coding-loop/FR-155 the loop runner lands through the repository's one land queue
# protects: coding-loop/FR-12499 a landing that holds the lock asks for a landing's seat
defmodule Lagrange.Loop.LandQueueTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.Land

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp fixture(dir) do
    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: @spec_text,
        radius: "coupled"
      })

    repo!(dir, %{"c" => change}, config: @config)
  end

  # A lane worktree on `lane/l` with one commit, queued before the runner lands.
  defp queued_lane(root, dir) do
    lane = Path.join(dir, "lane")
    git!(root, ["worktree", "add", "-q", "-b", "lane/l", lane, "main"])
    write!(lane, "lib/lane.ex", "lane")
    git!(lane, ["add", "-A"])
    git!(lane, ["commit", "-q", "-m", "lane work"])
    {:ok, _} = Queue.enqueue(lane, "lane/l", change: "l")
    lane
  end

  @tag scenario: "coding-loop/FR-155/S6"
  test "the runner enqueues its change after the queued lane and lands after it", %{dir: dir} do
    root = fixture(dir)
    queued_lane(root, dir)
    test = self()

    steps = fn step, entry, _lane ->
      send(test, {:lane_step, step, entry["branch"]})
      :ok
    end

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}],
        review: [verdict("pass")],
        land_steps: steps
      )

    assert root |> git!(["log", "--first-parent", "--format=%s", "main"]) |> String.split("\n") ==
             ["c", "Land l", "fixture"]

    assert_received {:lane_step, :handback, "lane/l"}
    assert_received {:lane_step, :prepush, "lane/l"}
    assert Queue.queue(root) == []
  end

  @tag scenario: "coding-loop/FR-12499/S1"
  test "the gate of a landing asks for a landing's seat, and nothing after it does", %{dir: dir} do
    root = repo!(dir, %{})
    wt = Path.join(dir, "wt")
    git!(root, ["worktree", "add", "-q", "-b", "loop/c/x", wt, "main"])
    write!(wt, "lib/c.ex", "c")
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "Add c"])
    test = self()

    grade = fn _wt ->
      send(test, {:class, System.get_env("LAGRANGE_MIX_CLASS")})
      %{passed: true, findings: []}
    end

    assert {:ok, _} =
             Land.queued(root, wt, "loop/c/x", "main", subject: "c", grade: grade, static: false)

    assert_received {:class, "land"}
    assert System.get_env("LAGRANGE_MIX_CLASS") == nil
  end
end
