defmodule Gatehouse.HeavyAwayTest do
  @moduledoc """
  `testing/FR-1448`: a gate that holds a heavy seat gives it up while one of
  its steps runs on another seat, and takes it again after. The gate is the
  overload rerun of `Gatehouse.GatesOverloadTest`: `sobelow` fails over the
  local ceiling and reruns on `dev1` of `Gatehouse.HeavySeatsFixture`, whose
  stub `ssh` runs `DIR/remote-hook` while the remote step runs.
  """
  # protects: testing/FR-1448, a gate holding the local heavy seat while its step waits on another seat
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
    port = Gatehouse.Ports.heavy_port()

    Config.put_scoped(:heavy_port, port)
    Config.put_scoped(:heavy_runs, 1)
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, root)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    Config.put_scoped(:cheap_env, %{})
    Config.put_scoped(:loadavg, Path.join(root, "loadavg"))
    Config.put_scoped(:host_seats, [])

    Config.put_scoped(:env, %{
      "PATH" => seats.bin <> ":" <> System.get_env("PATH", ""),
      "XDG_STATE_HOME" => root,
      "GATEHOUSE_SEAT_CPUS" => "14",
      "GATEHOUSE_OVERLOAD_WAIT_MS" => "0",
      "GATEHOUSE_LOAD_PER_CPU" => nil,
      "GATEHOUSE_LOCAL_ONLY" => nil
    })

    on_exit(fn -> :persistent_term.erase(Gate) end)

    {:ok, seats: seats, root: root, port: port}
  end

  # A `sobelow` that fails at load 52, over the local ceiling of 21.
  defp steps(root) do
    sobelow = fn _argv ->
      File.write!(Path.join(root, "loadavg"), "52 52 52\n")
      {:error, "sobelow finding"}
    end

    [
      %Gatehouse.Step{name: "sobelow", run: sobelow, fix: nil, after: [], needs: []}
    ]
  end

  defp listening?(port) do
    case :gen_tcp.connect({127, 0, 0, 1}, port, [active: false], 1_000) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        true

      {:error, _} ->
        false
    end
  end

  # The stub `ssh` runs this while the remote step runs: whether anything
  # listens on the local seat's port then.
  defp remote_hook(dir, port, probe) do
    hook = Path.join(dir, "remote-hook")

    File.write!(hook, """
    #!/bin/bash
    if (exec 3<>/dev/tcp/127.0.0.1/#{port}) 2>/dev/null; then echo held; else echo free; fi > #{probe}
    """)

    File.chmod!(hook, 0o755)
  end

  defp drain(out) do
    receive do
      {:mix_shell, _kind, [line]} -> drain(out <> IO.iodata_to_binary(line) <> "\n")
    after
      0 -> out
    end
  end

  describe "testing/FR-1448/S1" do
    @describetag scenario: "testing/FR-1448/S1"

    test "the seat is free while the step runs on another seat and held again after",
         %{seats: seats, root: root, port: port} do
      probe = Path.join(seats.dir, "seat-during")
      remote_hook(seats.dir, port, probe)
      :persistent_term.put(Gate, steps(root))

      Gates.main(:prepush, [gates: Gate], free: 40 * @gib)
      out = drain("")

      assert out =~ ~r/sobelow\s+ENVIRONMENT \(overload\)/, out
      assert File.read!(probe) =~ "free", out
    end
  end

  describe "testing/FR-1448/S2" do
    @describetag scenario: "testing/FR-1448/S2"

    test "a run that took the seat meanwhile keeps it; the holder takes it back after", %{
      port: port
    } do
      parent = self()

      Gatehouse.HeavyRun.hold("mix prepush", fn ->
        assert listening?(port)

        other =
          Gatehouse.HeavyRun.away("sobelow on dev1", fn ->
            refute listening?(port)

            other =
              Task.async(fn ->
                {:ok, _token, release} = Gatehouse.HeavyRun.admit("queued run")
                send(parent, :other_holds)
                Process.sleep(1_500)
                released = System.monotonic_time(:millisecond)
                release.()
                released
              end)

            assert_receive :other_holds, 10_000
            other
          end)

        back = System.monotonic_time(:millisecond)
        assert back >= Task.await(other, 10_000)
        assert listening?(port)
        assert Gatehouse.HeavyRun.inside?()
      end)

      refute listening?(port)
    end
  end
end
