defmodule Gatehouse.StepCpuTest do
  @moduledoc """
  `testing/FR-1388`: a `gate_step` event holds `cpu_s`, the CPU seconds of
  the OS processes the step started plus its share of the BEAM's own.
  """
  # protects: testing/FR-1388, a gate step's recorded CPU seconds
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.StepCpu

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  # Each measurement runs its gate in a peer node of its own: a step's BEAM
  # share is of the node's whole runtime, and the peer's runtime and its
  # `Gatehouse.StepCpu` are the step's alone, whatever async neighbours run
  # here. The peer takes this node's code path and this module's binary.
  {:module, measure, binary, _} =
    defmodule Measure do
      @moduledoc false

      alias Gatehouse.{Catches, Gates, Step}

      @busy "w() { awk 'BEGIN { for (i = 0; i < 6e7; i++) s += i }'; times; }; w & w & wait"

      def busy(root) do
        caller = self()
        run = fn _ -> send(caller, {:out, elem(System.cmd("sh", ["-c", @busy]), 0)}) end
        Catches.record(root, "precommit", Gates.run([step("busy", run)]), env: %{})

        receive do
          {:out, out} -> out
        after
          0 -> nil
        end
      end

      def idle(root) do
        run = fn _ -> System.cmd("sleep", ["3"]) end
        Catches.record(root, "precommit", Gates.run([step("idle", run)]), env: %{})
      end

      def idle_after_work(root) do
        Gates.run([step("quick", fn _ -> System.cmd("true", []) end)])
        Enum.reduce(1..300_000_000, 0, &+/2)

        run = fn _ -> System.cmd("sleep", ["1"]) end
        Catches.record(root, "precommit", Gates.run([step("idle", run)]), env: %{})
      end

      def vm(root) do
        run = fn _ -> Enum.reduce(1..100_000_000, 0, &+/2) end
        Catches.record(root, "precommit", Gates.run([step("vm", run)]), env: %{})
      end

      def quick(root) do
        run = fn _ -> System.cmd("true", []) end
        Catches.record(root, "precommit", Gates.run([step("quick", run)]), env: %{})
      end

      defp step(name, run), do: %Step{name: name, run: run, fix: nil}
    end

  @measure {measure, binary}

  setup %{tmp_dir: dir} do
    repo!(dir, %{"a.txt" => "a"})
    %{root: dir}
  end

  @times ~r/(\d+)m([\d.]+)s\s+(\d+)m([\d.]+)s/

  @tag subject: "testing/FR-1388/S1"
  test "a step that starts busy children counts their CPU", %{root: root} do
    out = in_peer(:busy, root)

    reported = reported(out)
    assert reported >= 4
    assert [%{"data" => %{"cpu_s" => cpu}}] = steps(root)
    assert cpu >= 0.75 * reported
  end

  @tag subject: "testing/FR-1388/S2"
  test "a step that only waits uses almost none", %{root: root} do
    in_peer(:idle, root)

    assert [%{"data" => %{"cpu_s" => cpu}}] = steps(root)
    assert cpu < 0.5
  end

  @tag subject: "testing/FR-1388/S2"
  test "a waiting step does not count the BEAM's work before it started", %{root: root} do
    in_peer(:idle_after_work, root)

    assert [%{"data" => %{"cpu_s" => cpu}}] = steps(root)
    assert cpu < 0.5
  end

  test "a step busy in the VM counts the BEAM's share", %{root: root} do
    in_peer(:vm, root)

    assert [%{"data" => %{"cpu_s" => cpu}}] = steps(root)
    assert cpu >= 0.5
  end

  test "a step whose OS processes were never read writes no cpu_s", %{root: root} do
    in_peer(:quick, root)

    assert [%{"data" => data}] = steps(root)
    refute Map.has_key?(data, "cpu_s")
  end

  test "a Linux stat line reads its parent and its user and system time" do
    line = "1234 (a b) c) S 77 1 1 0 -1 4194560 100 0 0 0 250 50 0 0 20 0 1 0 1 1 1\n"
    assert StepCpu.stat(line, 100) == {77, 3000}
  end

  # Runs `Measure.<fun>(root)` in a fresh peer node and returns its result.
  defp in_peer(fun, root) do
    {measure, binary} = @measure
    paths = Enum.flat_map(:code.get_path(), &[~c"-pa", &1])
    {:ok, peer, _node} = :peer.start_link(%{connection: 0, args: paths})

    try do
      {:ok, _apps} = :peer.call(peer, :application, :ensure_all_started, [:mix])
      :ok = :peer.call(peer, Mix, :shell, [Mix.Shell.Quiet])
      {:module, ^measure} = :peer.call(peer, :code, :load_binary, [measure, ~c"nofile", binary])
      :peer.call(peer, measure, fun, [root], 90_000)
    after
      :peer.stop(peer)
    end
  end

  defp reported(out) do
    for [_, um, us, sm, ss] <- Regex.scan(@times, out), reduce: 0.0 do
      sum -> sum + minutes(um, us) + minutes(sm, ss)
    end
  end

  defp minutes(m, s), do: String.to_integer(m) * 60 + elem(Float.parse(s), 0)

  defp steps(root) do
    root
    |> Gatehouse.Events.path()
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
    |> Enum.filter(&(&1["kind"] == "gate_step"))
  end
end
