defmodule Gatehouse.HeavyGateHostTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1616, an agents-only host routes every check to a
  # remote seat, waits on a refusing seat and fails after two lost retries

  import ExUnit.CaptureIO

  alias Gatehouse.HeavyRun.{GateHost, Route}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp report(seat, prepush, load) do
    %{
      "seat" => seat,
      "cpus" => 32,
      "load" => load,
      "ceiling" => 48.0,
      "heavy_seats" => 1,
      "held" => [],
      "queued" => [],
      "durations" => %{
        "prepush" => %{"seconds" => prepush, "samples" => 5, "source" => "history"}
      },
      "transport" => 30
    }
  end

  @check %{name: "check-178"}

  @tag scenario: "testing/FR-1616/S1"
  test "the local estimate wins on the default host and loses on an agents-only host" do
    local = report("dev2", 100, 1.0)
    remotes = [{@check, {:ok, report("check-178", 900, 1.0)}}]

    assert {:local, kept} = Route.decide("prepush", local, [], remotes)
    assert String.ends_with?(kept, "-> local"), kept

    assert {{:remote, @check}, line} =
             Route.decide("prepush", local, [], remotes, gate_host: true)

    assert line =~ "-> check-178 (checks: :gate_host, never local)", line

    silent = [{@check, {:error, "does not answer within 20 s"}}]
    assert {:local, _line} = Route.decide("prepush", local, [], silent)

    assert {{:remote, @check}, _line} =
             Route.decide("prepush", local, [], silent, gate_host: true)

    assert {:local, _line} = Route.decide("prepush", local, [], [], gate_host: true)
  end

  @tag scenario: "testing/FR-1616/S2"
  test "a refusing seat is asked again, and a lost one fails after two retries" do
    me = self()
    sleep = fn ms -> send(me, {:slept, ms}) end
    answers = :counters.new(1, [])

    refusing_then_ran = fn ->
      :counters.add(answers, 1, 1)

      if :counters.get(answers, 1) < 3,
        do: {:refused, "lagrange-lane-gate: 8 idle cores of 32, below the floor of 10"},
        else: {:ran, 0}
    end

    out =
      capture_io(fn ->
        assert {:ran, 0} = GateHost.call(@check, refusing_then_ran, sleep: sleep, every_ms: 10)
      end)

    assert :counters.get(answers, 1) == 3
    assert_received {:slept, 10}
    assert out =~ "below the floor of 10; checks: :gate_host, asking again"

    lost = :counters.new(1, [])

    losing = fn ->
      :counters.add(lost, 1, 1)
      {:lost, "lost the connection after the run started (exit 255)"}
    end

    capture_io(fn ->
      assert {:failed, line} = GateHost.call(@check, losing, sleep: sleep)
      assert line =~ "check-178 lost the connection", line
      assert line =~ "2 retries spent; checks: :gate_host, the run does not run here", line
    end)

    assert :counters.get(lost, 1) == 3

    capture_io(fn ->
      refusing = fn -> {:refused, "refused the run (exit 75)"} end

      assert {:failed, line} =
               GateHost.call(@check, refusing, sleep: sleep, every_ms: 1000, bound_ms: 3000)

      assert line =~ "check-178 refused the run (exit 75), still after 3 s", line
    end)
  end

  @tag scenario: "testing/FR-1616/S3"
  test "the knob reads the loop host profile and the environment over it", %{tmp_dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    File.write!(profile, "[name: \"dev2\", checks: :gate_host]\n")

    Gatehouse.Config.put_scoped(:env, %{
      "LAGRANGE_LOOP_HOST" => profile,
      "GATEHOUSE_CHECKS" => nil
    })

    assert GateHost.on?()

    Gatehouse.Config.put_scoped(:env, %{
      "LAGRANGE_LOOP_HOST" => profile,
      "GATEHOUSE_CHECKS" => "anywhere"
    })

    refute GateHost.on?()

    Gatehouse.Config.put_scoped(:env, %{
      "LAGRANGE_LOOP_HOST" => Path.join(dir, "none.exs"),
      "GATEHOUSE_CHECKS" => nil
    })

    refute GateHost.on?()

    Gatehouse.Config.put_scoped(:env, %{
      "LAGRANGE_LOOP_HOST" => Path.join(dir, "none.exs"),
      "GATEHOUSE_CHECKS" => "gate_host"
    })

    assert GateHost.on?()
  end
end
