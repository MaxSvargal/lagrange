defmodule Gatehouse.BudgetCensusTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1352, the heavy-run status counts the VMs left busy-waiting
  # guards: matching beam.smp anywhere in a line counts a shell that only names it

  alias Gatehouse.Budget.Schedulers
  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Heavy

  @list """
  /usr/bin/beam.smp -sbwt none -- -root /x
  /usr/bin/beam.smp +sbwt none +sbwtdcpu none -- -root /x
  /opt/erts/bin/beam.smp -- -root /y
  bash -c ps -axo args= | grep beam.smp
  """

  defp status_lines do
    ExUnit.CaptureIO.capture_io(fn -> Heavy.run(["status"]) end)
    |> String.split("\n", trim: true)
  end

  @tag scenario: "testing/FR-1352/S1"
  test "testing/FR-1352/S1 the VMs are counted" do
    assert Schedulers.census(@list) == {3, 1}

    Config.put_scoped(:ps_command, {"printf", ["%s", @list]})
    assert List.last(status_lines()) == "vms: 3 running, 1 without busy-wait off"
  end

  @tag scenario: "testing/FR-1352/S2"
  test "testing/FR-1352/S2 an unreadable process list is named, not fatal" do
    Config.put_scoped(:ps_command, {"sh", ["-c", "exit 1"]})
    assert List.last(status_lines()) =~ ~r/^vms: unknown/

    Config.put_scoped(:ps_command, {"no-such-ps-command", []})
    assert List.last(status_lines()) =~ ~r/^vms: unknown/
  end
end
