# guards: testing/FR-2074 and deployment/FR-2301 read one role setting for the garbage bound, the seat registry lists every lane-gate seat clone, and the entry's settings carry the fetch and garbage bounds; text checks, since a role play refuses a converged host
defmodule LagrangeHost.LoopHostSeatGarbageRoleTest do
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")

  defp read(rel), do: File.read!(Path.join(@role, rel))

  test "the defaults hold each bound once" do
    defaults = read("defaults/main.yml")
    assert defaults =~ ~r/^lagrange_seat_garbage_hours: 6$/m
    assert defaults =~ ~r/^lagrange_loop_lane_gate_fetch_seconds: 600$/m
  end

  test "the seat prune's service and registry read the role's bound and seat clones" do
    assert read("templates/lagrange-seat-prune.service.j2") =~
             "Environment=GATEHOUSE_SEAT_GARBAGE_HOURS={{ lagrange_seat_garbage_hours }}"

    registry = read("tasks/seat_prune.yml")
    assert registry =~ "{% for row in lagrange_loop_lane_gate_rows"
    assert registry =~ "range(2, (lagrange_loop_lane_gate_seats | int) + 1)"
  end

  test "the entry's settings carry both bounds and the helper is installed beside it" do
    env = read("templates/lane-gate.env.j2")
    assert env =~ "LANE_GATE_FETCH_S={{ lagrange_loop_lane_gate_fetch_seconds | string | quote }}"
    assert env =~ "LANE_GATE_GARBAGE_HOURS={{ lagrange_seat_garbage_hours | string | quote }}"
    assert read("tasks/checkouts.yml") =~ "src: lagrange-seat-fetch"
  end
end
