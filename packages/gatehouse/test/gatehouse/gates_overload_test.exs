defmodule Gatehouse.GatesOverloadTest do
  @moduledoc """
  `testing/FR-1349`: a step that failed over its seat's load ceiling runs
  once more on the least loaded seat under its ceiling, and passes the gate
  as `ENVIRONMENT (overload)` when that rerun is green. The local seat is
  `mac` at ceiling 21 (14 CPUs); the remote one `dev1` of
  `Gatehouse.HeavySeatsFixture` at ceiling 24, load 6. The stub step
  `sobelow` sets the local load while it runs and fails, so it fails on any
  seat over its ceiling.
  """
  # protects: testing/FR-1349, an overload red that fails the gate, reruns on the loaded seat, or reruns a calm red
  # protects: testing/FR-1349, an overload red whose green rerun leaves the steps that need it skipped, which fails the gate
  # protects: testing/FR-1476, a precommit step's rerun that waits in the check host's heavy queue
  use ExUnit.Case, async: true

  import Gatehouse.HeavySeatsFixture

  alias Gatehouse.{Config, Gates}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @gib 1024 * 1024 * 1024

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: :persistent_term.get(__MODULE__)
  end

  setup %{tmp_dir: dir} do
    seats = two_seats(dir, remote_env: [{"GATEHOUSE_SEAT_CPUS", "16"}])
    File.write!(Path.join(seats.remote.dir, "loadavg"), "6 6 6\n")
    root = seats.local.dir

    # This test's own seams; the persistent step list is keyed by this module's `Gate`.
    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, root)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    Config.put_scoped(:cheap_env, %{})

    Config.put_scoped(:loadavg, Path.join(root, "loadavg"))

    Config.put_scoped(:env, %{
      "PATH" => seats.bin <> ":" <> System.get_env("PATH", ""),
      "XDG_STATE_HOME" => root,
      "GATEHOUSE_SEAT_CPUS" => "14",
      "GATEHOUSE_OVERLOAD_WAIT_MS" => "0",
      "GATEHOUSE_LOAD_PER_CPU" => nil,
      "GATEHOUSE_LOCAL_ONLY" => nil
    })

    on_exit(fn -> :persistent_term.erase(Gate) end)

    {:ok, seats: seats, root: root}
  end

  # A `sobelow` that runs at `load` and fails: the load the gate reads as
  # the step ends, and the one this seat shows the rerun.
  defp sobelow(root, load) do
    run = fn _argv ->
      File.write!(Path.join(root, "loadavg"), "#{load} #{load} #{load}\n")
      {:error, "sobelow finding"}
    end

    %Gatehouse.Step{name: "sobelow", run: run, fix: nil, after: [], needs: []}
  end

  # A stub step `name` that runs at `load` and fails, as `sobelow/2`.
  defp failing(root, name, load), do: %{sobelow(root, load) | name: name}

  defp prepush(steps), do: gate(:prepush, steps)

  defp gate(gate, steps) do
    :persistent_term.put(Gate, steps)

    raised =
      try do
        Gates.main(gate, [gates: Gate], free: 40 * @gib)
        false
      rescue
        Mix.Error -> true
      end

    %{raised: raised, out: drain("")}
  end

  defp drain(out) do
    receive do
      {:mix_shell, _kind, [line]} -> drain(out <> IO.iodata_to_binary(line) <> "\n")
    after
      0 -> out
    end
  end

  defp ssh_calls(dir) do
    case File.read(Path.join(dir, "ssh-calls")) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  defp overload_events(root),
    do: Gatehouse.Events.read(root, kind: "step_overload", with_test: true)

  describe "testing/FR-1349/S1" do
    @describetag scenario: "testing/FR-1349/S1"

    test "an overload red reruns green on the remote seat", %{seats: seats, root: root} do
      %{raised: raised, out: out} = prepush([sobelow(root, 52)])

      refute raised, out
      assert out =~ ~r/sobelow\s+ENVIRONMENT \(overload\)/, out
      assert out =~ "failed on mac, load 52/21", out
      assert out =~ "passed on dev1, load 6/24", out
      assert ssh_calls(seats.dir) =~ "lagrange-lane-gate dev1 step:sobelow", ssh_calls(seats.dir)

      assert [%{"data" => %{"step" => "sobelow", "rerun" => %{"seat" => "dev1"}}}] =
               overload_events(root)

      [step] =
        Gatehouse.Events.read(root, kind: "gate_step", with_test: true)
        |> Enum.filter(&(&1["data"]["step"] == "sobelow"))

      assert step["data"]["load_max"] == 52.0
      assert step["data"]["ceiling"] == 21.0
    end
  end

  describe "testing/FR-1349/S2" do
    @describetag scenario: "testing/FR-1349/S2"

    test "an overload red that is red again fails with both outputs", %{seats: seats, root: root} do
      File.write!(Path.join(seats.dir, "remote-exit"), "1\n")
      %{raised: raised, out: out} = prepush([sobelow(root, 52)])

      assert raised, out
      assert out =~ ~r/sobelow\s+FAILED/, out
      assert out =~ "first run (mac, load 52/21", out
      assert out =~ "sobelow finding", out
      assert out =~ "rerun (dev1, load 6/24", out
      assert out =~ "remote-out step:sobelow", out
      assert overload_events(root) == []
    end
  end

  describe "testing/FR-1476/S1" do
    @describetag scenario: "testing/FR-1476/S1"

    test "a precommit step reruns on a busy check host at once", %{seats: seats, root: root} do
      # The check host's heavy queue holds two prepushes and queues three.
      now = System.os_time(:microsecond)
      pid = System.pid()
      File.mkdir_p!(seats.remote.queue)

      tickets =
        for(n <- 1..2, do: %{"id" => "held-#{n}", "state" => "running", "admitted" => now}) ++
          for n <- 1..3, do: %{"id" => "queued-#{n}", "state" => "queued"}

      for {ticket, n} <- Enum.with_index(tickets) do
        Gatehouse.HeavyRun.Queue.Tickets.write(
          seats.remote.queue,
          Map.merge(ticket, %{"kind" => "prepush", "pid" => pid, "enqueued" => now + n})
        )
      end

      %{raised: raised, out: out} = gate(:precommit, [failing(root, "test", 52)])

      refute raised, out
      assert ssh_calls(seats.dir) =~ "lagrange-lane-gate dev1 precommit-step:test"
      refute ssh_calls(seats.dir) =~ ~r/lagrange-lane-gate dev1 step:test/
      refute out =~ ~r/^.*\bqueued\b.*$/m, out
      assert out =~ ~r/test\s+ENVIRONMENT \(overload\)/, out
      assert out =~ "passed on dev1, load 6/24", out
    end
  end

  describe "testing/FR-1349/S3" do
    @describetag scenario: "testing/FR-1349/S3"

    test "a calm red does not rerun", %{seats: seats, root: root} do
      %{raised: raised, out: out} = prepush([sobelow(root, 12)])

      assert raised, out
      assert out =~ ~r/sobelow\s+FAILED/, out
      refute out =~ "rerunning", out
      refute ssh_calls(seats.dir) =~ "step:sobelow"
      assert overload_events(root) == []
    end
  end

  # A step that needs other steps, runs at a calm load and records each run in `ran`.
  defp needing(root, name, needs, result \\ :ok) do
    run = fn _argv ->
      File.write!(Path.join(root, "ran"), name <> "\n", [:append])
      File.write!(Path.join(root, "loadavg"), "12 12 12\n")
      result
    end

    %Gatehouse.Step{name: name, run: run, fix: nil, after: [], needs: needs}
  end

  defp ran(root) do
    case File.read(Path.join(root, "ran")) do
      {:ok, text} -> String.split(text)
      _ -> []
    end
  end

  # Over the ceiling and red here; its rerun on `dev1` is green. The steps
  # that run after it run on a calm seat.
  defp held_back(root, last \\ :ok) do
    prepush([
      sobelow(root, 52),
      needing(root, "affected", ["sobelow"]),
      needing(root, "quarantine", ["sobelow", "affected"], last)
    ])
  end

  describe "the steps an overload red held back run after it" do
    test "the steps an overload red held back run after its green rerun", %{root: root} do
      %{raised: raised, out: out} = held_back(root)

      refute raised, out
      assert ran(root) == ["affected", "quarantine"]
      assert out =~ ~r/sobelow\s+ENVIRONMENT \(overload\)/, out
      assert out =~ ~r/affected\s+ok/, out
      assert out =~ ~r/quarantine\s+ok/, out
      assert out =~ "==> held back by sobelow, which passed its rerun: affected, quarantine", out
    end
  end

  describe "the steps an overload red held back and fail" do
    test "a red of a step held back fails the gate", %{root: root} do
      %{raised: raised, out: out} = held_back(root, {:error, "a real finding"})

      assert raised, out
      assert ran(root) == ["affected", "quarantine"]
      assert out =~ ~r/quarantine\s+FAILED/, out
      assert out =~ "a real finding", out
    end
  end

  describe "the steps an overload red held back stay blocked" do
    test "a step another red blocks too is not held back" do
      red = fn name, status, kind ->
        %Gatehouse.Result{
          step: %Gatehouse.Step{name: name, run: nil, fix: nil},
          status: status,
          kind: kind
        }
      end

      blocked = fn name, by ->
        %{red.(name, :blocked, nil) | blocked_by: by}
      end

      results = [
        red.("gettext", :environment, :overload),
        red.("calm", :failed, nil),
        blocked.("affected", ["gettext", "calm"]),
        blocked.("quarantine", ["gettext", "affected"]),
        blocked.("canary", ["gettext"]),
        %{red.("text", :blocked, :cheap_red) | blocked_by: ["gettext"]}
      ]

      assert [%{name: "canary"}] = Gatehouse.Gates.Overload.held_back(results)
    end

    test "a red rerun runs no step it held back", %{seats: seats, root: root} do
      File.write!(Path.join(seats.dir, "remote-exit"), "1\n")
      %{raised: raised, out: out} = held_back(root)

      assert raised, out
      assert ran(root) == []
      assert out =~ ~r/affected\s+skipped, sobelow failed/, out
    end
  end
end
