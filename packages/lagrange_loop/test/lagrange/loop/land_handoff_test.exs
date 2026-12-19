# guards: coding-loop/FR-155 and coding-loop/FR-641, a finished change is
# handed to the land queue from a lane of its own and its run ends; the
# watch settles the landing, and a returned one is repaired by a new run.
defmodule Lagrange.Loop.LandHandoffTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.Train
  alias Lagrange.Loop.Store.Event

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"], land: [handoff: true]]"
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

  defp handed!(root) do
    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}], review: [verdict("pass")])

    {loop, hd(events(loop, "land_queued")).data}
  end

  defp lander!(root, steps \\ fn _step, _entry, _lane -> :ok end),
    do: Queue.run(root, steps: steps, prune: fn _root, _opts -> %{freed: 0} end)

  test "the run queues its finished change from a lane of its own and ends", %{dir: dir} do
    root = fixture(dir)
    {loop, queued} = handed!(root)

    assert events(loop, "finish_gate") == []
    assert events(loop, "landed") == []
    assert git!(root, ["log", "-1", "--format=%s", "main"]) == "fixture"

    assert [entry] = Queue.queue(root)
    assert entry["branch"] == queued["branch"]
    assert entry["head"] == queued["head"]
    assert entry["lane"] == queued["lane"]
    assert entry["owner"] == nil

    assert queued["lane"] == Train.lane(Path.join(dir, "worktrees"), queued["branch"])
    assert git!(queued["lane"], ["rev-parse", "HEAD"]) == queued["head"]
    assert {:error, _} = git(worktree(loop), ["symbolic-ref", "-q", "HEAD"])
    assert Train.handed(root, "c").kind == "land_queued"
  end

  test "the watch records the lander's landing under the run and drops its lane", %{dir: dir} do
    root = fixture(dir)
    {loop, queued} = handed!(root)
    lander!(root)

    assert :ok = Train.handed_off(root, push: false)

    main = git!(root, ["rev-parse", "main"])
    assert [%{data: landed}] = events(loop, "landed")
    assert landed["merge"] == main
    assert landed["pushed"] == false
    assert Train.handed(root, "c").kind == "landed"
    refute File.exists?(queued["lane"])

    assert {:error, _} =
             git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> queued["branch"]])

    assert [%{kind: "unpushed"}] = Lagrange.Loop.Inbox.items(root)

    assert :ok = Train.handed_off(root, push: false)
    assert length(events(loop, "landed")) == 1
  end

  test "a returned landing is recorded and a new run repairs it and queues again", %{dir: dir} do
    root = fixture(dir)
    {loop, queued} = handed!(root)

    lander!(root, fn
      :prepush, _entry, _lane -> {:error, "test: 1 failure in test/c1_test.exs:4"}
      _step, _entry, _lane -> :ok
    end)

    assert :ok = Train.handed_off(root, push: false)

    assert [%{data: returned}] = events(loop, "land_returned")
    assert returned["step"] == "prepush"
    assert returned["finding"] =~ "test/c1_test.exs:4"
    assert Queue.queue(root) == []
    refute File.exists?(queued["lane"])

    assert {:ok, _} =
             git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> queued["branch"]])

    assert git!(root, ["log", "-1", "--format=%s", "main"]) == "fixture"

    {{:ok, :converged, repair}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 2"}}],
        review: [verdict("pass")],
        from: %{"c" => queued["branch"]}
      )

    assert [%{data: red}] = events(repair, "land_red")
    assert hd(red["findings"]) =~ "test/c1_test.exs:4"
    assert [%{data: %{"kind" => "gate"}}] = events(repair, "finish_repair")
    assert [%{data: again}] = events(repair, "land_queued")
    assert again["head"] != queued["head"]
    assert [%{"head" => head}] = Queue.queue(root)
    assert head == again["head"]
  end

  defp wait(decision, id), do: decision.waiting |> List.keyfind(id, 0) |> elem(1)

  describe "the watch" do
    defp queued_event!(root, loop, branch, head) do
      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: "c",
          kind: "land_queued",
          data: %{"branch" => branch, "head" => head, "lane" => "/nonexistent", "base" => "main"}
        },
        action: :record
      )
    end

    defp converged_loop!(root) do
      commit = git!(root, ["rev-parse", "HEAD"])

      loop =
        Ash.create!(
          Lagrange.Loop.Store.Loop,
          %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit},
          action: :start
        )

      branch = Lagrange.Loop.Worktree.branch("c", String.slice(loop.id, 0, 8))
      git!(root, ["branch", branch, commit])
      {Ash.update!(loop, %{outcome: :converged}, action: :finish), branch, commit}
    end

    defp move_main!(root) do
      write!(root, "lib/fix.ex", "fix #{System.unique_integer([:positive])}")
      git!(root, ["add", "-A"])
      git!(root, ["commit", "-q", "-m", "move main"])
    end

    test "holds a change whose branch waits in the land queue, across base commits", %{dir: dir} do
      root = repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})})
      {loop, branch, head} = converged_loop!(root)
      {:ok, _} = Queue.enqueue(root, branch, change: "c", lane: Path.join(dir, "lane"))
      queued_event!(root, loop, branch, head)

      decision = tick(root)
      assert decision.start == []
      assert wait(decision, "c") =~ "waits in the land queue"

      move_main!(root)
      decision = tick(root)
      assert decision.start == []
      assert wait(decision, "c") =~ "waits in the land queue"
    end

    @tag scenario: "coding-loop/FR-2070/S1"
    test "a failed entry a newer hand-off of its change took over leaves the queue",
         %{dir: dir} do
      root = fixture(dir)
      {loop, queued} = handed!(root)
      File.rm_rf!(queued["lane"])
      lander!(root)
      assert [_stuck] = Queue.queue(root)
      queued_event!(root, loop, "loop/c/newer", queued["head"])

      assert :ok = Train.handed_off(root, push: false)
      assert Queue.queue(root) == []
      assert_returned(root, queued)
    end

    @tag scenario: "coding-loop/FR-10394/S2"
    test "a failed entry no hand-off names leaves the queue with its outcome and an item, its dirty lane kept",
         %{dir: dir} do
      root = fixture(dir)
      {loop, queued} = handed!(root)
      File.write!(Path.join(queued["lane"], "lib/c1.ex"), "uncommitted\n")
      lander!(root)
      assert [_stuck] = Queue.queue(root)
      queued_event!(root, loop, "loop/c/newer", queued["head"])

      assert :ok = Train.handed_off(root, push: false)
      assert Queue.queue(root) == []
      item = assert_returned(root, queued)
      assert item.reason =~ "uncommitted"
      assert File.read!(Path.join(queued["lane"], "lib/c1.ex")) == "uncommitted\n"
    end

    defp assert_returned(root, %{"branch" => branch, "head" => head}) do
      assert %{"outcome" => "superseded", "reason" => "returned"} =
               root |> Queue.status() |> Map.fetch!(:outcomes) |> List.last()

      key = "train:#{branch}:#{head}"
      assert item = Enum.find(Lagrange.Loop.Inbox.items(root), &(&1.key == key))
      item
    end

    test "starts a returned change again at once, from its branch", %{dir: dir} do
      root = repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})})
      {loop, branch, head} = converged_loop!(root)
      queued_event!(root, loop, branch, head)

      assert tick(root).start == [["c"]]
      assert [%{data: %{"step" => "queue"}}] = events(loop, "land_returned")
      assert_received {:started, "code", ["c"], opts}
      assert opts[:from]["c"] == branch
    end
  end
end
