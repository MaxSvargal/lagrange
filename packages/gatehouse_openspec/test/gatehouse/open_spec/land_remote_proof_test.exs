defmodule Gatehouse.OpenSpec.LandRemoteProofTest do
  # protects: coding-loop/FR-682 - the lander proves a lane on a remote seat, the host seats file's first, and waits out a busy seat
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.Steps

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    put(main, ".gatehouse.exs", "[land: [proof: :remote, proof_attempts: 2, proof_retry_s: 7]]\n")
    git_init(main)
    commit(main, "init")

    x = Path.join([dir, "wt", "x"])
    git(main, ["worktree", "add", "-q", "-b", "lane/x", x, "main"])
    put(x, "x.txt", "x\n")
    commit(x, "Add x")

    {:ok, calls} = Agent.start_link(fn -> [] end)
    {:ok, main: main, x: x, calls: calls}
  end

  defp seat(name), do: %{name: name, host: "host-" <> name, repo: "repo", remote: "server"}

  # The proof's seams: `answers` maps a seat's name to the answers of its
  # successive starts; each start records the seat and the head it was
  # given, and each pause records its milliseconds instead of sleeping.
  # `seats: false` leaves the seats to `Gatehouse.HeavyRun.Remote`.
  defp proof(calls, answers, opts \\ []) do
    {:ok, script} = Agent.start_link(fn -> answers end)

    start = fn seat, lane, gate ->
      Agent.update(calls, &[{:start, seat.name, gate, head(lane)} | &1])

      Agent.get_and_update(script, fn script ->
        case Map.fetch!(script, seat.name) do
          [answer] -> {answer, script}
          [answer | rest] -> {answer, Map.put(script, seat.name, rest)}
        end
      end)
    end

    pause = fn ms -> Agent.update(calls, &[{:pause, ms} | &1]) end

    seams = [start: start, pause: pause]
    seats = Keyword.get_lazy(opts, :seats, fn -> Enum.map(Map.keys(answers), &seat/1) end)

    Gatehouse.Config.put_scoped(
      :land_proof,
      if(seats, do: [{:seats, seats} | seams], else: seams)
    )
  end

  # The finish gate with the real prepush step: the handback passes.
  defp steps do
    fn
      :prepush, entry, lane -> Steps.run_step(:prepush, entry, lane)
      _step, _entry, _lane -> :ok
    end
  end

  defp starts(calls, name) do
    for {:start, ^name, gate, head} <- calls |> Agent.get(& &1) |> Enum.reverse(),
        do: {gate, head}
  end

  defp pauses(calls), do: for({:pause, ms} <- Agent.get(calls, & &1), do: ms)

  defp head(path) do
    {out, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: path)
    String.trim(out)
  end

  defp merges(main) do
    {out, 0} = System.cmd("git", ~w(log --merges --format=%s main), cd: main)
    String.split(out, "\n", trim: true)
  end

  @tag scenario: "coding-loop/FR-682/S1"
  test "a busy seat passes the proof to the next seat, which lands the lane", ctx do
    proof(ctx.calls, %{"a" => [{:refused, "seat busy (exit 75)"}], "b" => [{:ran, 0}]})
    assert {:ok, _} = Land.enqueue(ctx.x, "lane/x", change: "x")
    lane_head = head(ctx.x)

    assert {:ok, [%{"outcome" => "landed"}]} = Land.run(ctx.main, steps: steps())

    assert starts(ctx.calls, "a") == [{"prepush", lane_head}]
    assert starts(ctx.calls, "b") == [{"prepush", lane_head}]
    assert pauses(ctx.calls) == []
    assert merges(ctx.main) == ["Land x"]
  end

  @tag scenario: "coding-loop/FR-682/S2"
  test "every seat busy for every round leaves the entry waiting and the run exits 75", ctx do
    proof(ctx.calls, %{
      "a" => [{:refused, "seat busy (exit 75)"}],
      "b" => [{:refused, "ssh: timeout"}]
    })

    assert {:ok, _} = Land.enqueue(ctx.x, "lane/x", change: "x")
    base = head(ctx.main)

    assert {75, text} = Land.command(ctx.main, ["run"], steps: steps())
    assert text =~ "waiting lane/x"

    assert length(starts(ctx.calls, "a")) == 2
    assert length(starts(ctx.calls, "b")) == 2
    assert pauses(ctx.calls) == [7_000]
    assert Enum.map(Land.queue(ctx.main), & &1["branch"]) == ["lane/x"]
    assert head(ctx.main) == base

    [last] = Land.status(ctx.main).outcomes |> Enum.take(-1)
    assert last["outcome"] == "waiting"
    assert last["branch"] == "lane/x"
    assert last["finding"] =~ "a (host-a): seat busy (exit 75)"
    assert last["finding"] =~ "b (host-b): ssh: timeout"
  end

  @tag scenario: "coding-loop/FR-682/S3"
  test "a proof that ran red fails the lane at prepush and is not tried again", ctx do
    proof(ctx.calls, %{"a" => [{:ran, 1}, {:ran, 0}]})
    assert {:ok, _} = Land.enqueue(ctx.x, "lane/x", change: "x")

    assert {:error, [failed]} = Land.run(ctx.main, steps: steps())
    assert failed["outcome"] == "failed"
    assert failed["step"] == "prepush"
    assert failed["finding"] =~ "a (host-a) exited 1"
    assert length(starts(ctx.calls, "a")) == 1
    assert merges(ctx.main) == []
  end

  @tag scenario: "coding-loop/FR-682/S4"
  test "a proof whose connection was lost is tried again and lands", ctx do
    proof(ctx.calls, %{"a" => [{:ran, 255}, {:ran, 0}]})
    assert {:ok, _} = Land.enqueue(ctx.x, "lane/x", change: "x")

    assert {:ok, [%{"outcome" => "landed"}]} = Land.run(ctx.main, steps: steps())
    assert length(starts(ctx.calls, "a")) == 2
    assert pauses(ctx.calls) == [7_000]
    assert merges(ctx.main) == ["Land x"]
  end

  @tag scenario: "coding-loop/FR-682/S5"
  test "the host file's seats are asked first", ctx do
    put(ctx.x, ".gatehouse.exs", """
    [
      land: [proof: :remote, proof_attempts: 2, proof_retry_s: 7],
      handback: [host: "dev1", repo: "repo"]
    ]
    """)

    commit(ctx.x, "Hand back to dev1")

    file = Path.join(ctx.tmp_dir, "heavy-seats.exs")
    File.write!(file, ~s([repo: [check: [host: "gate@check"]]]\n))

    Gatehouse.Config.put_scoped(:env, %{
      "GATEHOUSE_HEAVY_SEATS" => file,
      "GATEHOUSE_LOCAL_ONLY" => nil
    })

    proof(ctx.calls, %{"dev1" => [{:ran, 0}], "check" => [{:ran, 0}]}, seats: false)
    assert {:ok, _} = Land.enqueue(ctx.x, "lane/x", change: "x")
    lane_head = head(ctx.x)

    assert {:ok, [%{"outcome" => "landed"}]} = Land.run(ctx.main, steps: steps())

    assert starts(ctx.calls, "check") == [{"prepush", lane_head}]
    assert starts(ctx.calls, "dev1") == []
    assert merges(ctx.main) == ["Land x"]
  end
end
