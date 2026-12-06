defmodule Gatehouse.GateSlotOffloadTest do
  use ExUnit.Case, async: true

  # protects: gates/FR-068, a precommit offload that takes its host from the seats the heavy router reads, by seat name
  # or repository, still takes a host address and names the row to write instead, and stays local naming a seat it cannot find

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)

  defp repo(dir, handback) do
    app = Path.join(dir, "app")
    File.mkdir_p!(app)
    File.write!(Path.join(app, ".gatehouse.exs"), "[handback: #{inspect(handback)}]\n")
    app
  end

  defp seats_file(dir, body) do
    path = Path.join(dir, "seats.exs")
    File.write!(path, body)
    path
  end

  # `Offload.plan/1` as the alias reads it in `app`, with the seats file at `seats`.
  defp plan(app, seats) do
    code = """
    Code.require_file(#{inspect(@source)})
    plan = Gatehouse.GateSlot.Offload.plan(offload: true)
    IO.puts("plan " <> inspect(plan && plan |> Map.take([:host, :repo, :remote]) |> Enum.sort()))
    """

    {out, 0} =
      System.cmd("elixir", ["-e", code],
        cd: app,
        stderr_to_stdout: true,
        env: [
          {"GATEHOUSE_HEAVY_SEATS", seats},
          {"GATEHOUSE_LOCAL_ONLY", nil}
        ]
      )

    out
  end

  @tag scenario: "gates/FR-068/S1"
  test "gates/FR-068/S1 a seat from the user's seats file", %{tmp_dir: dir} do
    app = repo(dir, seat: "loop")
    seats = seats_file(dir, ~s|[{"app", [loop: [host: "loop.example", remote: "origin"]]}]|)

    out = plan(app, seats)

    assert out =~ ~s|plan [host: "loop.example", remote: "origin", repo: "app"]|
    refute out =~ "gate slot:"
  end

  @tag scenario: "gates/FR-068/S1"
  test "gates/FR-068/S1 a seat is found by name before the repository's", %{tmp_dir: dir} do
    app = repo(dir, seat: "other", repo: "app")

    seats =
      seats_file(
        dir,
        ~s|[{"app", [loop: [host: "loop.example"], other: [host: "other.example"]]}]|
      )

    assert plan(app, seats) =~ ~s|host: "other.example"|
  end

  @tag scenario: "gates/FR-068/S2"
  test "gates/FR-068/S2 an address still works and is reported once", %{tmp_dir: dir} do
    app = repo(dir, host: "loop@192.0.2.10", repo: "app")

    out = plan(app, Path.join(dir, "none.exs"))

    assert out =~ ~s|plan [host: "loop@192.0.2.10", remote: "server", repo: "app"]|
    assert out =~ ~s|{"app", [loop: [host: "loop@192.0.2.10", remote: "server"]]}|
    assert length(String.split(out, "gate slot:")) == 2
  end

  @tag scenario: "gates/FR-068/S2"
  test "gates/FR-068/S2 a host name is not reported", %{tmp_dir: dir} do
    app = repo(dir, host: "loop@loop.example", repo: "app")
    refute plan(app, Path.join(dir, "none.exs")) =~ "gate slot:"
  end

  @tag scenario: "gates/FR-068/S3"
  test "gates/FR-068/S3 no seat, no move, and the seat is named as not found", %{tmp_dir: dir} do
    app = repo(dir, seat: "loop")

    out = plan(app, Path.join(dir, "none.exs"))

    assert out =~ "plan nil"
    assert out =~ "seat `loop`"
  end

  @git_env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@t"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@t"}
  ]

  defp git(args, cd) do
    {out, 0} = System.cmd("git", args, cd: cd, stderr_to_stdout: true, env: @git_env)
    String.trim(out)
  end

  # A mirror whose `main` is the lane's first commit; `ahead: true` adds one
  # commit the mirror lacks. A stub `ssh` keeps its arguments in `DIR/ssh-args`
  # and its stdin in `DIR/received`, and answers as a seat that ran the tree.
  defp seat_lane(dir, ahead) do
    mirror = Path.join(dir, "mirror.git")
    lane = Path.join(dir, "lane")
    git(~w(init -q --bare --initial-branch=main #{mirror}), dir)
    git(~w(init -q --initial-branch=main #{lane}), dir)
    git(["remote", "add", "server", mirror], lane)
    File.write!(Path.join(lane, "file.txt"), "c\n")
    git(~w(add file.txt), lane)
    git(~w(commit -q -m c), lane)
    git(~w(push -q server main), lane)
    base = git(~w(rev-parse HEAD), lane)

    if ahead do
      File.write!(Path.join(lane, "file.txt"), "d\n")
      git(~w(commit -q -a -m d), lane)
    end

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "ssh"), """
    #!/bin/sh
    while [ "$1" = -o ]; do shift 2; done
    echo "$*" > #{dir}/ssh-args
    cat > #{dir}/received
    echo "lane-gate: seat 1 of app runs tree $(git rev-parse 'HEAD^{tree}') in lagrange-runs.slice"
    """)

    File.chmod!(Path.join(bin, "ssh"), 0o755)
    %{lane: lane, mirror: mirror, bin: bin, base: base, head: git(~w(rev-parse HEAD), lane)}
  end

  # `Offload.run/4` of the lane's working tree to the stub seat.
  defp offload(%{lane: lane, bin: bin}) do
    code = """
    Code.require_file(#{inspect(@source)})
    plan = %{host: "seat", repo: "app", remote: "server", wait_ms: 0, load: fn -> 0.0 end, cores: 1, ceiling: 1.0}
    IO.puts("result " <> inspect(Gatehouse.GateSlot.Offload.run(plan, "precommit", "offloading", "runs here")))
    """

    {out, 0} =
      System.cmd("elixir", ["-e", code],
        cd: lane,
        stderr_to_stdout: true,
        env: [{"PATH", bin <> ":" <> System.get_env("PATH", "")} | @git_env]
      )

    out
  end

  describe "coding-loop/FR-770/S1" do
    @describetag scenario: "coding-loop/FR-770/S1"

    test "a tree equal to its base runs on the seat by its commit name", %{tmp_dir: dir} do
      lane = seat_lane(dir, false)

      out = offload(lane)

      assert out =~ "result {:ran, 0}", out
      refute out =~ "Refusing to create empty bundle", out
      refute out =~ "refused the run", out

      assert File.read!(Path.join(dir, "ssh-args")) =~
               "lagrange-lane-gate app precommit --commit=#{lane.base}"

      assert File.read!(Path.join(dir, "received")) == ""
    end
  end

  describe "testing/FR-1398/S2" do
    @describetag scenario: "testing/FR-1398/S2"

    test "a seat that prints its seat line and then nothing is ended at the quiet bound",
         %{tmp_dir: dir} do
      lane = seat_lane(dir, false)
      File.write!(Path.join(lane.lane, ".gatehouse.exs"), "[heavy_run: [hang_minutes: 0.025]]\n")
      pidfile = Path.join(dir, "ssh.pid")

      File.write!(Path.join(lane.bin, "ssh"), """
      #!/bin/sh
      cat > /dev/null
      echo "lane-gate: seat 1 of app runs tree abc in lagrange-runs.slice"
      sleep 600 &
      echo $! > #{pidfile}
      wait
      """)

      {micros, out} = :timer.tc(fn -> offload(lane) end)

      assert out =~ "hung: printed nothing", out
      assert micros < 30_000_000
    end
  end

  describe "coding-loop/FR-770/S2" do
    @describetag scenario: "coding-loop/FR-770/S2"

    test "a commit the seat lacks still goes as a bundle over the base", %{tmp_dir: dir} do
      lane = seat_lane(dir, true)

      out = offload(lane)

      assert out =~ "result {:ran, 0}", out
      args = File.read!(Path.join(dir, "ssh-args"))
      assert String.trim(args) =~ ~r/lagrange-lane-gate app$/, args
      bundle = Path.join(dir, "received")
      assert File.stat!(bundle).size > 0

      {verify, 0} =
        System.cmd("git", ["bundle", "verify", bundle], cd: lane.mirror, stderr_to_stdout: true)

      assert verify =~ lane.base, verify
      [_tip, _ref] = git(["bundle", "list-heads", bundle], lane.lane) |> String.split()
      refute out =~ "is not asked", out
      assert lane.head != lane.base
    end
  end
end
