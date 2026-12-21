# protects: coding-loop/FR-451 each preparation of a checkout records one `prepared` event with its wall and CPU time, source and seed hit, written once its last step ended, and the CLI prints the median, 90th percentile and hit rate
defmodule Lagrange.Loop.PreparedEventTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Prepared, Worktree}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  defp prepared(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "prepared")
    |> Ash.read!()
  end

  # A clock and a CPU reading the stub moves: each step takes 1 s of wall
  # time, the compile 30 s and 20 s of CPU.
  defp stubs do
    {:ok, clock} = Agent.start_link(fn -> %{wall: 0, cpu: 0} end)

    cmd = fn ["mix" | args], _dir, _env ->
      {wall, cpu} = if args == ["compile"], do: {30_000, 20_000}, else: {1_000, 100}
      Agent.update(clock, &%{&1 | wall: &1.wall + wall, cpu: &1.cpu + cpu})
      {"", 0}
    end

    opts = [
      cmd: cmd,
      clock: fn -> Agent.get(clock, & &1.wall) end,
      cpu: fn -> Agent.get(clock, & &1.cpu) end
    ]

    opts
  end

  @tag scenario: "coding-loop/FR-451/S1"
  test "a take from a seed records one event with its wall and CPU time, source and hit",
       %{dir: dir} do
    root = repo!(dir, %{})

    assert :ok =
             Worktree.prepare(
               root,
               stubs() ++ [root: root, source: "seed", offline: true]
             )

    assert [event] = prepared(root)
    assert event.kind == Prepared.kind()

    assert %{
             "wall_ms" => 32_000,
             "cpu_ms" => 20_200,
             "source" => "seed",
             "hit" => true,
             "miss" => false,
             "status" => "ok"
           } = event.data
  end

  @tag scenario: "coding-loop/FR-451/S1"
  test "a cold preparation that fails records its cost and no hit", %{dir: dir} do
    root = repo!(dir, %{})

    out = Enum.map_join(1..30, "\n", &"line #{&1}")

    cmd = fn ["mix" | args], _dir, _env ->
      if args == ["compile"], do: {out, 1}, else: {"", 0}
    end

    assert {:error, {:prepare, "compile", ^out}} =
             Worktree.prepare(root, cmd: cmd, root: root, clock: fn -> 0 end, cpu: fn -> 0 end)

    assert [%{data: %{"source" => "cold", "hit" => false, "status" => "failed"} = data}] =
             prepared(root)

    assert %{"failed_step" => "compile", "exit" => 1, "tail" => tail} = data
    assert tail == Enum.map_join(21..30, "\n", &"line #{&1}")
  end

  test "a step past the runner's deadline records a timeout", %{dir: dir} do
    root = repo!(dir, %{})

    cmd = fn ["mix" | args], _dir, _env ->
      if args == ["compile"], do: {"", 124}, else: {"", 0}
    end

    assert {:error, {:prepare, "compile", ""}} =
             Worktree.prepare(root, cmd: cmd, root: root, clock: fn -> 0 end, cpu: fn -> 0 end)

    assert [%{data: %{"failed_step" => "compile", "exit" => "timeout"}}] = prepared(root)
  end

  test "the default runner counts the CPU of the command it ran", %{dir: dir} do
    before = Prepared.cpu_ms()

    assert {_, 0} =
             Prepared.run_mix(
               ["sh", "-c", "i=0; while [ $i -lt 200000 ]; do i=$((i+1)); done"],
               dir,
               []
             )

    assert Prepared.cpu_ms() > before
  end

  @tag scenario: "coding-loop/FR-451/S2"
  test "the report over 10 events with 9 hits prints a 90 percent hit rate and the medians",
       %{dir: dir} do
    root = repo!(dir, %{})

    for n <- 1..10 do
      Prepared.record(root, nil, %{
        "wall_ms" => n * 1_000,
        "cpu_ms" => n * 500,
        "source" => if(n == 10, do: "cold", else: "slot"),
        "hit" => n != 10
      })
    end

    report = Prepared.report(Prepared.events(root, DateTime.add(DateTime.utc_now(), -60)))

    assert %{
             "count" => 10,
             "hit_rate" => 90,
             "wall_median_ms" => 5_000,
             "wall_p90_ms" => 9_000,
             "cpu_median_ms" => 2_500,
             "sources" => %{"slot" => 9, "cold" => 1}
           } = report

    out =
      capture_io(fn ->
        Mix.Tasks.Lagrange.Loop.command(["prepared", "--days", "1"], root: root)
      end)

    assert out =~ "prepared: 10 in 1 days (cold 1, slot 9)"
    assert out =~ "wall: median 5.0 s, 90th percentile 9.0 s"
    assert out =~ "seed hit rate: 90 percent"
  end
end
