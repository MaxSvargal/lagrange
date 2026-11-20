# protects: coding-loop/FR-362 a parked run's ask is a verdict stream row when it is raised, and its answer or withdrawal closes it
defmodule Lagrange.Loop.AskRowTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{AskStream, Runner}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @budget "[session_tokens: 220_000, soft_share: 0.8]"

  @note %{
    "partial" => true,
    "done" => "half the lot",
    "not_done" => "the other half",
    "learned" => "lots are keyed by sku",
    "fragile" => "nothing",
    "next" => "write the rest"
  }

  setup %{dir: dir} do
    stream = Path.join([dir, "verdicts", "stream.jsonl"])
    File.mkdir_p!(Path.dirname(stream))
    {:ok, stream: stream}
  end

  defp rows(stream),
    do: stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

  defp overflowed!(root) do
    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["x"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 180_000, 181_000], soft_note: @note},
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    {Enum.find(runs(loop), &(&1.task == "2.1")), loop, script}
  end

  defp root!(dir),
    do:
      repo!(
        dir,
        %{"x" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Build the lot\n- [ ] 2.2 Then\n"}},
        config: @budget
      )

  @tag scenario: "coding-loop/FR-362/S1"
  test "an overflow ask is a row addressed to the orchestrator when the run parks",
       %{dir: dir, stream: stream} do
    root = root!(dir)
    started = System.system_time(:second)
    {run, loop, _script} = overflowed!(root)
    ran = System.system_time(:second)
    assert run.state == :waiting
    assert run.ask =~ "overflow: choose continue"

    assert [row] = Enum.filter(rows(stream), &(&1["row"] == "ask" and &1["run"] == run.id))
    assert row["change"] == "x"
    assert row["task"] == "2.1"
    assert row["repo"] == "product"
    assert row["addressee"] == "orchestrator"
    assert row["ask"] == String.slice(run.ask, 0, 200)
    assert row["shape"] =~ "overflow: choose continue"

    # The row is written at the park, not when someone reads the inbox: its
    # stamp falls within the run that parked, before the inbox is read, and
    # the park's verdict is recorded in that same run.
    [parked] = Enum.filter(events(loop, "verdict"), &(&1.task_run_id == run.id))
    {:ok, at, _} = DateTime.from_iso8601(row["at"])
    assert DateTime.to_unix(at) in started..ran
    assert DateTime.to_unix(parked.inserted_at) in started..ran
    assert Enum.any?(AskStream.open(stream), &(&1["run"] == run.id))
  end

  @tag scenario: "coding-loop/FR-362/S2"
  test "an answer closes the ask and a withdrawn copy closes too", %{dir: dir, stream: stream} do
    root = root!(dir)
    {run, _loop, script} = overflowed!(root)
    copy = copy!(root, run)
    open = Enum.map(AskStream.open(stream), & &1["run"])
    assert run.id in open
    assert copy.id in open

    assert {:ok, _} =
             Runner.answer(root, String.slice(run.id, 0, 8), "continue: keep the sku keys",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _, _, _ -> check(d) end
             )

    closed = for %{"row" => "closed"} = row <- rows(stream), into: %{}, do: {row["run"], row}
    assert closed[run.id]["how"] == "answered"
    assert closed[copy.id]["how"] == "withdrawn"
    open = Enum.map(AskStream.open(stream), & &1["run"])
    refute run.id in open
    refute copy.id in open
  end

  test "a host without a stream directory gets no row and no error", %{dir: dir} do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_VERDICTS" => Path.join([dir, "none", "s.jsonl"])})
    root = root!(dir)
    {run, _loop, _script} = overflowed!(root)
    assert run.state == :waiting
    refute File.exists?(Path.join([dir, "none", "s.jsonl"]))
  end

  # A waiting run of the same change, task and ask on a loop of its own.
  defp copy!(root, run) do
    loop =
      Ash.create!(Loop, %{repo_root: root, changes: [run.change], base: "main", kind: "code"},
        action: :start
      )

    other =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: run.change, task: run.task, branch: "b"},
        action: :start
      )

    Ash.update!(other, %{ask: run.ask}, action: :park)
  end
end
