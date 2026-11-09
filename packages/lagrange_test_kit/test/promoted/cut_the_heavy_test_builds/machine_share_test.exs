defmodule Lagrange.Promoted.CutTheHeavyTestBuilds.MachineShareTest do
  @moduledoc """
  Promoted out of the archived change cut-the-heavy-test-builds.

  `testing/FR-066`: a share can hold across a machine's runs.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @shares Module.concat([LagrangeTestKit, Shares])

  defp run!(root) do
    name = :"shares_#{System.unique_integer([:positive])}"

    start_supervised!(
      {@shares, resources: [docker_host: {:machine, 1}], machine_root: root, name: name},
      id: name
    )

    name
  end

  defp holder(server) do
    parent = self()

    pid =
      spawn(fn ->
        :ok = @shares.claim(server, [:docker_host])
        send(parent, {:granted, self()})
        receive do: (:release -> :ok)
      end)

    pid
  end

  @tag scenario: "testing/FR-066/S1"
  test "two runs share one machine-wide unit", %{tmp_dir: root} do
    first = holder(run!(root))
    assert_receive {:granted, ^first}, 5_000

    second = holder(run!(root))
    refute_receive {:granted, ^second}, 1_500

    Process.exit(first, :kill)
    assert_receive {:granted, ^second}, 5_000
  end

  @tag scenario: "testing/FR-066/S2"
  test "a dead run's unit is free", %{tmp_dir: root} do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    unit = Path.join([root, "docker_host", "0"])
    File.mkdir_p!(unit)
    File.write!(Path.join(unit, "pid"), String.trim(pid))

    claimer = holder(run!(root))
    assert_receive {:granted, ^claimer}, 5_000
  end
end
