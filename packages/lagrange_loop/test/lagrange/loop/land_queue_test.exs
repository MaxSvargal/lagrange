# protects: coding-loop/FR-155 the loop runner lands through the repository's one land queue
defmodule Lagrange.Loop.LandQueueTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land, as: Queue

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
end
