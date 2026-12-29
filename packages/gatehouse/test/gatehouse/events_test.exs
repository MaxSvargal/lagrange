defmodule Gatehouse.EventsTest do
  use ExUnit.Case, async: true

  # protects: verification/FR-1127, every recorded gate outcome carries the
  # lane's context in one event envelope beside the catch ledger;
  # verification/FR-1184, a step event carries the tree its run's ledger records

  import Gatehouse.GitFixture

  alias Gatehouse.{Catches, Config, Events, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule TreeGate do
    @moduledoc false
    def steps(_gate) do
      [
        %Gatehouse.Step{name: "format", run: fn _ -> :ok end, fix: {:edit, "x"}},
        %Gatehouse.Step{name: "credo", run: fn _ -> Mix.raise("bad") end, fix: {:edit, "x"}}
      ]
    end
  end

  @lane_file %{
    "change" => "x",
    "task" => "2.1",
    "actor" => "subagent",
    "model" => "sonnet",
    "effort" => "medium"
  }

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(main)
    repo!(main, %{"a.txt" => "a"})
    lane = Path.join(dir, "lane")
    git!(main, ["worktree", "add", "-q", "-b", "lane/x", lane])

    File.write!(
      Path.join(String.trim(git!(lane, ~w(rev-parse --absolute-git-dir))), "gatehouse-lane.json"),
      JSON.encode!(@lane_file)
    )

    %{main: main, lane: lane}
  end

  @tag subject: "verification/FR-1127/S1"
  test "a gate step carries the lane's context", %{lane: lane} do
    Catches.record(lane, "precommit", Gates.run([fail("format")]), env: %{})

    assert [[_, "precommit", "format", "failed", _, short, "bad"]] = ledger(lane)
    assert [event] = events(lane, "gate_step")

    assert %{
             "lane" => "lane/x",
             "change" => "x",
             "task" => "2.1",
             "actor" => "subagent",
             "model" => "sonnet",
             "effort" => "medium",
             "ctx" => "lane",
             "source" => "precommit",
             "data" => %{"status" => "failed", "step" => "format", "gate" => "precommit"}
           } = event

    assert event["sha"] == String.trim(git!(lane, ~w(rev-parse HEAD)))
    assert String.starts_with?(event["sha"], short)
  end

  @tag subject: "verification/FR-1127/S2"
  test "the environment wins over the lane file", %{lane: lane} do
    env = %{"GATEHOUSE_ACTOR" => "loop", "GATEHOUSE_TASK" => "3.1"}
    Catches.record(lane, "precommit", Gates.run([fail("format")]), env: env)

    assert [event] = events(lane, "gate_step")

    assert %{"actor" => "loop", "task" => "3.1", "change" => "x", "model" => "sonnet"} = event
    assert event["effort"] == "medium"
    assert event["ctx"] == "env"
  end

  @tag subject: "verification/FR-1127/S3"
  test "unknown values are null and an inferred actor says so", %{main: main} do
    Catches.record(main, "precommit", Gates.run([fail("format")]), env: %{})

    Catches.record(main, "precommit", Gates.run([fail("format")]), env: %{"CLAUDECODE" => "1"})

    assert [first, second] = events(main, "gate_step")

    for event <- [first, second] do
      assert %{"change" => nil, "task" => nil, "model" => nil, "effort" => nil} = event
      assert event["ctx"] == "inferred"
      assert event["lane"] == "main"
    end

    assert first["actor"] == "person"
    assert second["actor"] == "orchestrator"
  end

  @tag subject: "verification/FR-1127/S4"
  test "an unwritable events file changes nothing", %{main: main, lane: lane} do
    writable = gate(main)

    path = Events.path(lane)
    File.write!(path, "")
    File.chmod!(path, 0o400)
    on_exit(fn -> File.chmod(path, 0o600) end)

    flush()
    unwritable = gate(lane)

    assert unwritable == writable
    assert_received {:mix_shell, :error, ["events not written: " <> named]}
    assert named =~ path
    assert File.read!(path) == ""
  end

  @tag subject: "verification/FR-1127/gate-run"
  test "a gate run is one gate_run event naming its failed step", %{lane: lane} do
    Catches.record(lane, "precommit", Gates.run([pass("compile"), fail("format")]),
      env: %{},
      seconds: 2.25
    )

    assert [run] = events(lane, "gate_run")

    assert %{"env" => <<_::binary-size(16)>>} = run["data"]

    assert Map.delete(run["data"], "env") == %{
             "gate" => "precommit",
             "status" => "failed",
             "seconds" => 2.3,
             "steps" => 2,
             "failed" => ["format"]
           }

    assert length(events(lane, "gate_step")) == 2
  end

  @tag subject: "verification/FR-1184/S4"
  test "a gate step carries the tree its run's ledger records", %{lane: lane} do
    Config.put_scoped(:root, lane)

    assert_raise Mix.Error, fn ->
      Gates.main(:nightly, [gates: TreeGate], free: 40 * 1024 * 1024 * 1024)
    end

    assert [["format", tree | _]] =
             Gates.ledger(:nightly, lane)
             |> File.read!()
             |> String.split("\n", trim: true)
             |> Enum.map(&String.split(&1, "\t"))

    assert tree =~ ~r/\A[0-9a-f]{40,64}\z/

    steps =
      for %{"data" => data} <- events(lane, "gate_step"), into: %{}, do: {data["step"], data}

    assert %{"format" => %{"tree" => ^tree}, "credo" => %{"tree" => ^tree}} = steps
  end

  @tag subject: "verification/FR-1127/context-command"
  test "mix gatehouse.events context writes the worktree's lane file", %{main: main, lane: lane} do
    File.rm!(Events.lane_file(lane))

    Events.write_context(
      lane,
      ~w(--change y --task 1.2 --actor subagent --model opus --effort high)
    )

    assert %{"change" => "y", "task" => "1.2", "actor" => "subagent", "ctx" => "lane"} =
             Events.context(lane, %{})

    assert Events.context(main, %{})["change"] == nil
  end

  defp gate(root) do
    results = Gates.run([pass("compile"), fail("format")])
    :ok = Catches.record(root, "precommit", results, env: %{})
    error = assert_raise Mix.Error, fn -> Gates.report("precommit", results) end

    rows =
      for [_time, gate, step, status, _seconds | rest] <- ledger(root),
          do: [gate, step, status | rest]

    {error.message, Enum.take(rows, -2)}
  end

  defp ledger(root) do
    root
    |> Catches.path()
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.split(&1, "\t"))
  end

  defp events(root, kind) do
    root
    |> Events.path()
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
    |> Enum.filter(&(&1["kind"] == kind))
  end

  defp flush do
    receive do
      {:mix_shell, _, _} -> flush()
    after
      0 -> :ok
    end
  end

  defp pass(name), do: %Step{name: name, run: fn _ -> :ok end, fix: {:edit, "x"}}
  defp fail(name), do: %Step{name: name, run: fn _ -> Mix.raise("bad") end, fix: {:edit, "x"}}

  test "the diff-check actors name the envelope's", %{main: main} do
    for {env, _} <- [
          {%{"GATEHOUSE_ACTOR" => "agent", "GATEHOUSE_LOOP" => "1"}, :loop_coder},
          {%{"GATEHOUSE_ACTOR" => "agent"}, :lane_agent},
          {%{"GATEHOUSE_ACTOR" => "runner"}, :loop_commit}
        ],
        do: Catches.record(main, "precommit", Gates.run([fail("format")]), env: env)

    assert ~w(loop subagent loop) == Enum.map(events(main, "gate_step"), & &1["actor"])
  end
end
