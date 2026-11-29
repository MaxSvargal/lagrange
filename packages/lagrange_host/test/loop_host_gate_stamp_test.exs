# protects: the converge that copies the gate scripts writes the Lagrange commit into lagrange-gate.stamp beside them, and lagrange-lane-gate names that commit, or the missing stamp, in its usage and its seat report (deployment/FR-1603)
defmodule LagrangeHost.LoopHostGateStampTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @gate Path.join(@role, "files/lagrange-lane-gate")

  defp gate(dir, args, stamp) do
    System.cmd("bash", [@gate | args],
      stderr_to_stdout: true,
      env: [
        {"LAGRANGE_GATE_STAMP", stamp},
        {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "lane-gate-demo.env")}
      ]
    )
  end

  defp stamp(dir, text) do
    path = Path.join(dir, "lagrange-gate.stamp")
    File.write!(path, text)
    path
  end

  @tag scenario: "deployment/FR-1603/S1"
  test "the role writes the stamp beside the scripts" do
    {:ok, tasks} = YamlElixir.read_from_file(Path.join(@role, "tasks/checkouts.yml"))
    {:ok, defaults} = YamlElixir.read_from_file(Path.join(@role, "defaults/main.yml"))

    gate =
      Enum.find_index(
        tasks,
        &(get_in(&1, ["ansible.builtin.copy", "src"]) == "lagrange-lane-gate")
      )

    at =
      Enum.find_index(
        tasks,
        &(get_in(&1, ["ansible.builtin.copy", "dest"]) == "{{ lagrange_loop_gate_stamp }}")
      )

    assert at && at > gate
    task = Enum.at(tasks, at)
    copy = task["ansible.builtin.copy"]

    assert copy["content"] =~ "commit {{ lagrange_source.commit }}"
    assert task["when"] == "lagrange_source is defined"
    refute "always" in List.wrap(task["tags"])
    assert defaults["lagrange_loop_gate_stamp"] =~ "lagrange_loop_lane_gate | dirname"
    assert defaults["lagrange_loop_gate_stamp"] =~ "/lagrange-gate.stamp"
  end

  @tag scenario: "deployment/FR-1603/S2"
  test "the usage and the seat report name the commit", %{tmp_dir: dir} do
    stamp = stamp(dir, "commit c0ffee1\n")

    assert {out, 2} = gate(dir, [], stamp)
    assert out =~ "usage: lagrange-lane-gate", out
    assert out =~ "scripts of lagrange c0ffee1 (#{stamp})", out

    clone = Path.join(dir, "clone")
    File.mkdir_p!(Path.join(clone, "_build/test/lib/gatehouse/ebin"))
    as = Path.join(dir, "as")
    File.write!(as, "#!/bin/sh\necho '{\"seat\":\"local\"}'\n")
    File.chmod!(as, 0o755)

    File.write!(Path.join(dir, "lane-gate-demo.env"), """
    LANE_GATE_LOGS=#{dir}
    LANE_GATE_CLONE=#{clone}
    LANE_GATE_AS=#{as}
    """)

    for args <- [~w(seat), ~w(seat --json)] do
      assert {out, 0} = gate(dir, ["demo", "heavy" | args], stamp)
      assert out =~ "lane-gate: scripts of lagrange c0ffee1 (#{stamp})", out
      assert out =~ ~s({"seat":"local"}), out
    end
  end

  @tag scenario: "deployment/FR-1603/S3"
  test "a missing stamp is named", %{tmp_dir: dir} do
    missing = Path.join(dir, "none/lagrange-gate.stamp")

    assert {out, 2} = gate(dir, [], missing)
    assert out =~ "no stamp at #{missing}", out
  end
end
