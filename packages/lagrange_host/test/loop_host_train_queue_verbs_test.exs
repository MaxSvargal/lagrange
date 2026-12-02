defmodule LagrangeHost.LoopHostTrainQueueVerbsTest do
  # protects: coding-loop/FR-1591 drop and requeue stop a train as a stop, never a red or a duplicate;
  # coding-loop/FR-1592 a train's prepush is admitted on the check host before lane precommits;
  # coding-loop/FR-1593 the train's wait for the host ends on the lane gate's admission.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @trainq Path.join(@role, "files/lagrange-trainq")
  @lane_gate Path.join(@role, "files/lagrange-lane-gate")

  defp sandbox(dir) do
    origin = Path.join(dir, "origin.git")
    work = Path.join(dir, "work")
    git(~w(init -q --bare -b main #{origin}))
    git(~w(clone -q #{origin} #{work}))
    git(~w(checkout -q -b main), cd: work)
    File.write!(Path.join(work, "f.txt"), "one\n")
    git(~w(add f.txt), cd: work)
    git(~w(commit -q -m c1), cd: work)
    git(~w(checkout -q -b lane/a), cd: work)
    File.write!(Path.join(work, "a.txt"), "a\n")
    git(~w(add a.txt), cd: work)
    git(~w(commit -q -m a), cd: work)
    git(~w(push -q origin main lane/a), cd: work)
    git(~w(clone -q #{origin} #{Path.join(dir, "base")}))
  end

  defp trainq(dir, args, env \\ []) do
    System.cmd("bash", [@trainq | args],
      env:
        [
          {"TRAINQ_SIM", "1"},
          {"TRAINQ_ROOT", Path.join(dir, "orch")},
          {"TRAINQ_BASE", Path.join(dir, "base")},
          {"TRAINQ_GATE_SSH", "echo gate"},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  defp state(dir, path), do: Path.join([dir, "orch/trainq", path])

  defp events(dir),
    do: dir |> state("events.log") |> File.read!() |> String.split("\n", trim: true)

  defp entries(dir, sub), do: Path.wildcard(state(dir, Path.join(sub, "*.entry")))

  defp waiting_entries(dir),
    do: Enum.flat_map(~w(queue split/* flight next half), &entries(dir, &1))

  defp sleeper do
    {pid, 0} = System.cmd("bash", ["-c", "sleep 300 > /dev/null 2>&1 < /dev/null & echo $!"])
    String.trim(pid)
  end

  defp alive?(pid), do: match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))

  # The queued entry of lane/a moved into the flight of train21-1203, whose gate runs as `pid`.
  defp in_flight(dir) do
    {_, 0} = trainq(dir, ["add", "lane/a"])
    [entry] = entries(dir, "queue")
    File.touch!(entry, 1_764_000_000)
    flight = state(dir, "flight")
    File.rename!(entry, Path.join(flight, Path.basename(entry)))
    File.touch!(Path.join(flight, Path.basename(entry)), 1_764_000_000)
    pid = sleeper()
    File.write!(Path.join(flight, "NAME"), "train21-1203\n")
    for f <- ~w(pid gate.pid), do: File.write!(Path.join(flight, f), pid <> "\n")
    File.write!(Path.join(flight, "gate"), "\n")
    {Path.basename(entry, ".entry"), pid}
  end

  @tag scenario: "coding-loop/FR-1591/S1"
  @tag :flock
  test "a dropped running entry leaves no hold", %{tmp_dir: dir} do
    sandbox(dir)
    {id, pid} = in_flight(dir)

    assert {out, 0} = trainq(dir, ["drop", id])
    assert out == "dropped lagrange #{id}\n"
    refute alive?(pid)
    assert waiting_entries(dir) == []
    refute File.exists?(state(dir, "flight/NAME"))
    assert [_] = entries(dir, "dropped")

    log = events(dir)

    assert Enum.any?(
             log,
             &(&1 =~ ~r/Z STOPPED train21-1203 by drop #{id} .*stopped, no red and no hold/)
           )

    assert Enum.any?(log, &(&1 =~ ~r/Z DROPPED #{id} by /))
    refute Enum.any?(log, &(&1 =~ ~r/ RED | HELD-RED |HELD /))
    assert File.ls!(state(dir, "held")) == []
  end

  @tag scenario: "coding-loop/FR-1591/S2"
  @tag :flock
  test "a requeue keeps one entry at its old place", %{tmp_dir: dir} do
    sandbox(dir)
    {id, pid} = in_flight(dir)

    assert {out, 0} = trainq(dir, ["requeue", id])
    assert out == "requeued lagrange #{id}\n"
    refute alive?(pid)
    assert [entry] = waiting_entries(dir)
    assert entry == state(dir, "queue/#{id}.entry")
    assert File.stat!(entry, time: :posix).mtime == 1_764_000_000

    log = events(dir)

    assert Enum.any?(
             log,
             &(&1 =~ ~r/Z STOPPED train21-1203 by requeue #{id} .*back=\[ #{id} \]$/)
           )

    assert Enum.any?(log, &(&1 =~ ~r/Z REQUEUED-BY-HAND #{id} by \S+: at its old place$/))
    refute Enum.any?(log, &(&1 =~ ~r/ RED | HELD-RED /))

    assert {_, 0} = trainq(dir, ["requeue", id])
    assert [^entry] = waiting_entries(dir)
  end

  @tag scenario: "coding-loop/FR-1591/S3"
  @tag :flock
  test "a requeue of one of two entries for one branch is refused and names the other", %{
    tmp_dir: dir
  } do
    sandbox(dir)
    {id, pid} = in_flight(dir)
    twin = "20261203T000000-lane_a_twin"
    File.cp!(state(dir, "flight/#{id}.entry"), state(dir, "queue/#{twin}.entry"))

    assert {out, 3} = trainq(dir, ["requeue", id])
    assert out =~ "requeue refused: entry #{twin} holds lane/a too"
    assert alive?(pid)
    assert File.exists?(state(dir, "flight/#{id}.entry"))
    System.cmd("kill", [pid])
  end

  # A lane gate conf with only its logs, and a queue of detached runs, one file per run named by its
  # arrival time, as the entry writes them.
  defp lane_gate(dir, queued) do
    logs = Path.join(dir, "logs")
    queue = Path.join(logs, "lane-gate-demo-queue")
    File.mkdir_p!(queue)
    conf = Path.join(dir, "lane-gate-demo.env")
    File.write!(conf, "LANE_GATE_LOGS=#{logs}\nLANE_GATE_CLONE=#{Path.join(dir, "clone")}\n")

    for {id, gate, arrived} <- queued do
      File.mkdir_p!(Path.join(logs, "lane-gate-demo-runs/#{id}"))
      name = String.pad_leading(Integer.to_string(arrived), 12, "0") <> "-" <> id
      File.write!(Path.join(queue, name), "#{gate} tree-#{id}\n")
    end

    fn id ->
      {out, 0} =
        System.cmd("bash", [@lane_gate, "demo", "status", id],
          env: [{"LAGRANGE_LANE_GATE_CONF", conf}, {"HOME", dir}],
          stderr_to_stdout: true
        )

      out
    end
  end

  @tag scenario: "coding-loop/FR-1592/S1"
  test "the train takes the next free seat ahead of a waiting lane precommit", %{tmp_dir: dir} do
    now = System.os_time(:second)
    status = lane_gate(dir, [{"pc1", "precommit", now - 120}, {"tr1", "prepush", now - 60}])

    assert status.("tr1") =~ "queued 1"
    assert status.("pc1") =~ "queued 2"
  end

  @tag scenario: "coding-loop/FR-1592/S2"
  test "a precommit that has waited over the lane wait goes ahead of the train", %{tmp_dir: dir} do
    now = System.os_time(:second)
    status = lane_gate(dir, [{"pc1", "precommit", now - 31 * 60}, {"tr1", "prepush", now - 60}])

    assert status.("pc1") =~ "queued 1"
    assert status.("tr1") =~ "queued 2"
  end

  # A flight waiting for room to gate, and the lane gate's admission as a stub answering `answer`
  # with `code`; lgtrain is a stub that ends at once.
  defp waiting_gate(dir, answer, code) do
    sandbox(dir)
    {_, 0} = trainq(dir, ["status"])
    flight = state(dir, "flight")
    File.write!(Path.join(flight, "NAME"), "train30-1203\n")
    File.write!(Path.join(flight, "gatewait"), "train30-1203\ntrain/train30-1203\n\n\n")

    admit = Path.join(dir, "admit")

    File.write!(
      admit,
      "#!/bin/sh\necho \"$*\" >> \"$(dirname \"$0\")/admit.log\"\nprintf '%s\\n' \"$ANSWER\"\nexit $CODE\n"
    )

    File.chmod!(admit, 0o755)
    lgtrain = Path.join(dir, "lgtrain")
    File.write!(lgtrain, "#!/bin/sh\nexit 0\n")
    File.chmod!(lgtrain, 0o755)

    trainq(dir, ["tick", "lagrange"], [
      {"TRAINQ_ADMIT_CMD", admit},
      {"TRAINQ_LGTRAIN", lgtrain},
      {"ANSWER", answer},
      {"CODE", Integer.to_string(code)}
    ])
  end

  @tag scenario: "coding-loop/FR-1593/S1"
  test "the train starts when the admission admits it and names the pressure it read", %{
    tmp_dir: dir
  } do
    waiting_gate(dir, "admit prepush; pressure some avg60=4.10, free memory 21000 MB", 0)

    assert File.read!(Path.join(dir, "admit.log")) == "lagrange admission prepush\n"
    assert [gating] = Enum.filter(events(dir), &(&1 =~ " GATING train30-1203 "))
    assert gating =~ "admitted=[pressure some avg60=4.10, free memory 21000 MB]"
    refute File.exists?(state(dir, "flight/gatewait"))
  end

  @tag scenario: "coding-loop/FR-1593/S2"
  test "the train keeps waiting when the admission refuses and names the free memory", %{
    tmp_dir: dir
  } do
    waiting_gate(
      dir,
      "wait prepush: 3000 MB free, under the reserve of 6400 MB; pressure some avg60=1.00, free memory 3000 MB",
      75
    )

    refute Enum.any?(events(dir), &(&1 =~ " GATING "))
    assert [wait] = Enum.filter(events(dir), &(&1 =~ " WAIT-SEATS train30-1203: "))

    assert wait =~
             "admission: 3000 MB free, under the reserve of 6400 MB; pressure some avg60=1.00, free memory 3000 MB"

    assert File.exists?(state(dir, "flight/gatewait"))
  end
end
