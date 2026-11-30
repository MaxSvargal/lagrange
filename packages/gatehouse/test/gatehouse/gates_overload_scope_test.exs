defmodule Gatehouse.GatesOverloadScopeTest do
  @moduledoc """
  `testing/FR-1422`: the overload rerun of a suites step. A red a test that
  failed alone proved is not rerun; any other reruns only the test files the
  first run did not pass. The seats are those of `gates_overload_test.exs`:
  `mac` at ceiling 21, `dev1` at load 6 over 24.
  """
  # protects: testing/FR-1422, a proven red that reruns or waits, or a rerun that runs files the first run passed
  use ExUnit.Case, async: true

  import Gatehouse.HeavySeatsFixture

  alias Gatehouse.{Config, Gates}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @gib 1024 * 1024 * 1024
  @files ["test/a_test.exs", "test/b_test.exs", "test/c_test.exs"]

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

  # A suites step `affected` that runs at load 52 and fails with `stats`, as
  # `Gatehouse.Tests.Lanes` leaves them.
  defp suites(root, stats) do
    run = fn _argv ->
      File.write!(Path.join(root, "loadavg"), "52 52 52\n")
      Process.put(:gatehouse_step_stats, stats)
      {:error, "the suite failed in: gatehouse-r1"}
    end

    %Gatehouse.Step{name: "affected", run: run, fix: nil, after: [], needs: [], suites: true}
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

  defp ssh_calls(dir) do
    case File.read(Path.join(dir, "ssh-calls")) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  defp overload_events(root),
    do: Gatehouse.Events.read(root, kind: "step_overload", with_test: true)

  describe "testing/FR-1422/S1" do
    @describetag scenario: "testing/FR-1422/S1"

    test "a red proven alone is not rerun", %{seats: seats, root: root} do
      stats = %{"fails_alone" => ["test/a_test.exs:3 (gatehouse-r1)"], "not_passed" => @files}
      %{raised: raised, out: out} = prepush([suites(root, stats)])

      assert raised, out
      refute out =~ "rerunning it once", out
      refute ssh_calls(seats.dir) =~ "step:affected", ssh_calls(seats.dir)
      assert overload_events(root) == []

      assert out =~
               "affected: failed at load 52 over ceiling 21 on mac; not rerun: test/a_test.exs:3 (gatehouse-r1) failed alone",
             out
    end
  end

  describe "testing/FR-1422/S2" do
    @describetag scenario: "testing/FR-1422/S2"

    test "a timed-out item reruns its files alone", %{seats: seats, root: root} do
      %{raised: raised, out: out} = prepush([suites(root, %{"not_passed" => @files})])

      refute raised, out
      [call] = seats.dir |> ssh_calls() |> String.split("\n") |> Enum.filter(&(&1 =~ "step:"))

      assert call =~
               ~r/lagrange-lane-gate dev1 step:affected (--commit=\w+ )?--files #{Enum.join(@files, ",")}/

      refute call =~ "--all"
      assert out =~ ~r/affected\s+ENVIRONMENT \(overload\)/, out

      assert [%{"data" => %{"step" => "affected", "rerun" => %{"files" => @files}}}] =
               overload_events(root)
    end
  end

  describe "testing/FR-1422/S3" do
    @describetag scenario: "testing/FR-1422/S3"

    test "a red rerun names what it ran", %{seats: seats, root: root} do
      File.write!(Path.join(seats.dir, "remote-exit"), "1")
      %{raised: raised, out: out} = prepush([suites(root, %{"not_passed" => @files})])

      assert raised, out
      assert out =~ "first run (mac, load 52/21", out

      assert out =~
               ~r/rerun \(dev1, load 6\/24, \d+ s, 3 files: #{Enum.join(@files, ", ")}\), exit 1/,
             out

      assert out =~ "remote-out step:affected", out
    end
  end
end
