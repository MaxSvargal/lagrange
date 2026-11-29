defmodule Gatehouse.OverloadRefusedTest do
  @moduledoc """
  `testing/FR-1450/S2`: a seat that refuses an overload rerun before it ran
  the step is no failed rerun; the step reruns on another seat. On dev1 on
  2026-11-21 the affected step of a train prepush printed "check is not
  asked: the bundle failed (...)" as its failed rerun. The seats are those
  of `Gatehouse.GatesOverloadTest`: `mac` at ceiling 21, `dev1` at 24.
  """
  # protects: testing/FR-1450, a check host's refusal to start a rerun counted as the rerun failing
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

  # A `sobelow` that fails at load 52, over the local ceiling.
  defp sobelow(root) do
    run = fn _argv ->
      File.write!(Path.join(root, "loadavg"), "52 52 52\n")
      {:error, "sobelow finding"}
    end

    %Gatehouse.Step{name: "sobelow", run: run, fix: nil, after: [], needs: []}
  end

  defp prepush(steps) do
    :persistent_term.put(Gate, steps)

    raised =
      try do
        Gates.main(:prepush, [gates: Gate], free: 40 * @gib)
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

  # While dev1 refuses, the local load falls under its ceiling.
  defp refuse_and_calm(seats, root) do
    File.write!(Path.join(seats.dir, "remote-refuse"), "lagrange-lane-gate: all seats are busy\n")
    hook = Path.join(seats.dir, "remote-hook")
    File.write!(hook, "#!/bin/bash\necho '6 6 6' > #{Path.join(root, "loadavg")}\n")
    File.chmod!(hook, 0o755)
  end

  describe "testing/FR-1450/S2" do
    @describetag scenario: "testing/FR-1450/S2"

    # The local rerun is `mix gatehouse.step sobelow --all` in the fixture's
    # seat, which has no such task: the rerun is on mac, whatever it exits.
    test "a seat that refuses the rerun passes it to a seat under its ceiling",
         %{seats: seats, root: root} do
      refuse_and_calm(seats, root)
      %{out: out} = prepush([sobelow(root)])

      assert out =~
               "dev1 refused the run (exit 75: lagrange-lane-gate: all seats are busy); rerunning it on another seat",
             out

      assert out =~ "rerun (mac, load 6/21", out
      refute out =~ "rerun (dev1", out
    end

    test "with no other seat under its ceiling the first red stands, with the refusal",
         %{seats: seats, root: root} do
      File.write!(
        Path.join(seats.dir, "remote-refuse"),
        "lagrange-lane-gate: all seats are busy\n"
      )

      %{raised: raised, out: out} = prepush([sobelow(root)])

      assert raised, out
      assert out =~ "sobelow finding", out
      refute out =~ "rerun (dev1", out
      assert out =~ "no seat came under its ceiling", out
    end
  end
end
