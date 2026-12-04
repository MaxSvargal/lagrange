defmodule Gatehouse.GatesLoadRedTest do
  @moduledoc """
  `testing/FR-1479`: a failed step whose failures are all timeouts, at a
  highest load over the core budget, reruns once and is `ENVIRONMENT
  (load-red)` when green. The local seat `mac` has 32 CPUs (ceiling 48) and a
  core budget of 40; `dev1` of `Gatehouse.HeavySeatsFixture` is at load 6.
  """
  # protects: testing/FR-1479, a timeouts-only red under load over the budget that fails at once, a mixed or calm red that reruns, or a rerun that is not reported load-red
  use ExUnit.Case, async: true

  import Gatehouse.HeavySeatsFixture

  alias Gatehouse.Gates.Overload
  alias Gatehouse.{Config, Gates, Result, Step}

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
      "GATEHOUSE_SEAT_CPUS" => "32",
      "GATEHOUSE_BUDGET_CORES" => "40",
      "GATEHOUSE_OVERLOAD_WAIT_MS" => "0",
      "GATEHOUSE_LOAD_PER_CPU" => nil,
      "GATEHOUSE_LOCAL_ONLY" => nil
    })

    on_exit(fn -> :persistent_term.erase(Gate) end)

    {:ok, seats: seats, root: root}
  end

  defp timeouts(count) do
    blocks =
      for n <- 1..count do
        "  #{n}) test slow #{n} (Mod.Test)\n     test/a_test.exs:#{n}\n" <>
          "     ** (ExUnit.TimeoutError) test timed out after 60000ms\n"
      end

    "#{count} failures\n" <> Enum.join(blocks, "\n")
  end

  defp assertion do
    "  9) test wrong (Mod.Test)\n     test/a_test.exs:9\n" <>
      "     Assertion with == failed\n"
  end

  defp failing(root, load, message) do
    run = fn _argv ->
      File.write!(Path.join(root, "loadavg"), "#{load} #{load} #{load}\n")
      {:error, message}
    end

    %Step{name: "affected", run: run, fix: nil, after: [], needs: []}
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

  describe "testing/FR-1479/S1" do
    @describetag scenario: "testing/FR-1479/S1"

    test "a timeouts-only red under load reruns green", %{seats: seats, root: root} do
      %{raised: raised, out: out} = prepush([failing(root, 44, timeouts(7))])

      refute raised, out
      assert out =~ ~r/affected\s+ENVIRONMENT \(load-red\)/, out
      assert out =~ "load 44", out
      assert out =~ "budget 40", out
      assert out =~ "7 timeouts", out

      assert File.read!(Path.join(seats.dir, "ssh-calls")) =~ "step:affected"

      assert [%{"data" => %{"step" => "affected", "budget" => 40, "timeouts" => 7}}] =
               Gatehouse.Events.read(root, kind: "step_load_red", with_test: true)
    end

    test "a rerun that fails with timeouts alone again is load-red", %{root: root} do
      first = %Result{
        step: %Step{name: "affected", run: &is_list/1, fix: nil},
        status: :failed,
        message: timeouts(3)
      }

      both = %{first: "a, load 44/48, 9 s", second: "b, load 41/48, 8 s", line: "", data: %{}}

      assert %Result{status: :environment, kind: :load_red_again} =
               Overload.finish(first, 1, timeouts(2), both, root, :load_red)

      assert %Result{status: :failed} =
               Overload.finish(first, 1, assertion(), both, root, :load_red)
    end
  end

  describe "testing/FR-1479/S3" do
    @describetag scenario: "testing/FR-1479/S3"

    test "a mixed red does not rerun", %{seats: seats, root: root} do
      message = timeouts(4) <> "\n" <> assertion()
      %{raised: raised, out: out} = prepush([failing(root, 44, message)])

      assert raised, out
      assert out =~ ~r/affected\s+FAILED/, out
      refute out =~ "load-red", out
      refute File.exists?(Path.join(seats.dir, "ssh-calls"))
    end

    test "a calm red does not rerun", %{seats: seats, root: root} do
      %{raised: raised, out: out} = prepush([failing(root, 30, timeouts(4))])

      assert raised, out
      assert out =~ ~r/affected\s+FAILED/, out
      refute out =~ "load-red", out
      refute File.exists?(Path.join(seats.dir, "ssh-calls"))
    end
  end
end
