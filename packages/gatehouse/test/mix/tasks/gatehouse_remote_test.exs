defmodule Mix.Tasks.GatehouseRemoteTest do
  # protects: testing/FR-1446, `mix gatehouse.remote` sends a tree to a remote seat attached or detached, attaches to
  # and asks a detached run by its id, and records an ended run's verdict on its tree once; coding-loop/FR-723, a lane
  # with no commit over the mirror's base is still sent
  # protects: testing/FR-1506, a newer detached run of a branch and gate cancels the earlier one on its seat
  # protects: testing/FR-1457, `--wait` waits out a busy ci seat and exits with the gate's status,
  # 75 when no seat took the run
  # guards: Mix.Tasks.Gatehouse.Remote
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The seat's `ssh`: records its arguments, appends them to STUB_ARGS.log, records its stdin, prints STUB_REPLY and exits STUB_EXIT.
  @ssh ~S"""
  #!/bin/sh
  printf '%s\n' "$@" > "$STUB_ARGS"
  echo "$*" >> "$STUB_ARGS.log"
  cat > "$STUB_STDIN"
  cat "$STUB_REPLY"
  exit "$(cat "$STUB_EXIT" 2>/dev/null || echo 0)"
  """

  @attach "mix gatehouse.remote attach R1 --seat loop@host"

  defp git(args, cd) do
    {out, 0} =
      System.cmd("git", args,
        cd: cd,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    String.trim(out)
  end

  setup %{tmp_dir: dir} do
    mirror = Path.join(dir, "mirror.git")
    lane = Path.join(dir, "lane")
    bin = Path.join(dir, "bin")
    git(~w(init -q --bare --initial-branch=main #{mirror}), dir)
    git(~w(init -q --initial-branch=main #{lane}), dir)

    File.write!(Path.join(lane, ".gatehouse.exs"), """
    [handback: [host: "loop@host", path: "/home/loop/demo", remote: "server"]]
    """)

    File.write!(Path.join(lane, ".gitignore"), "_build/\n")
    git(~w(add .gatehouse.exs .gitignore), lane)
    git(~w(commit -q -m base), lane)
    git(["remote", "add", "server", mirror], lane)
    git(~w(push -q server main), lane)
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), lane)
    git(~w(commit -q -m edit), lane)

    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), @ssh)
    File.chmod!(Path.join(bin, "ssh"), 0o755)

    Config.put_scoped(:root, lane)

    Config.put_scoped(:env, %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_ARGS" => Path.join(dir, "args"),
      "STUB_STDIN" => Path.join(dir, "stdin"),
      "STUB_REPLY" => Path.join(dir, "reply"),
      "STUB_EXIT" => Path.join(dir, "exit")
    })

    %{lane: lane, tree: git(~w(rev-parse HEAD^{tree}), lane), head: git(~w(rev-parse HEAD), lane)}
  end

  defp reply(dir, text, status \\ 0) do
    File.write!(Path.join(dir, "reply"), text)
    File.write!(Path.join(dir, "exit"), "#{status}\n")
  end

  defp args(dir), do: dir |> Path.join("args") |> File.read!() |> String.split("\n", trim: true)

  # The task's output and its exit status.
  defp remote(args) do
    me = self()

    out =
      capture_io(fn ->
        status =
          try do
            Remote.run(args)
            0
          catch
            :exit, {:shutdown, status} -> status
          end

        send(me, {:status, status})
      end)

    assert_received {:status, status}
    {out, status}
  end

  defp prepush_rows(lane, tree),
    do:
      for(%{"gate" => "prepush", "tree" => ^tree} = row <- Gatehouse.Verdicts.all(lane), do: row)

  describe "testing/FR-1446/S1" do
    @describetag scenario: "testing/FR-1446/S1"

    test "a detach sends the bundle and prints the run id and its attach command", %{tmp_dir: dir} do
      reply(dir, """
      lane-gate: seat 1 of demo runs tree abc in lagrange-runs.slice as lagrange-lane-gate-demo-1
      lane-gate: run R1 of demo detached
      """)

      {out, 0} = remote(["prepush", "--detach"])

      assert Enum.take(args(dir), -5) ==
               ["lagrange-lane-gate", "demo", "prepush", "--grant=person", "--detach"]

      assert File.read!(Path.join(dir, "stdin")) =~ ~r/\A# v[23] git bundle/
      assert out =~ "run R1 on loop@host", out
      assert out =~ @attach, out
    end
  end

  describe "testing/FR-1446/S2" do
    @describetag scenario: "testing/FR-1446/S2"

    test "status of an ended green prepush records its verdict once and the HEAD's pass", %{
      tmp_dir: dir,
      lane: lane,
      tree: tree,
      head: head
    } do
      reply(dir, "lane-gate: run R1 of demo, gate prepush, tree #{tree}, exit 0\n")

      {out, 0} = remote(["status", "R1"])
      {_, 0} = remote(["status", "R1"])

      assert Enum.take(args(dir), -3) == ["demo", "status", "R1"]
      assert out =~ "exit 0", out

      assert [%{"status" => "ok", "run" => "R1", "seat" => "loop@host"}] =
               prepush_rows(lane, tree)

      assert Gatehouse.Gates.passed?("prepush", head, lane)
    end
  end

  describe "testing/FR-1446/S3" do
    @describetag scenario: "testing/FR-1446/S3"

    test "an attach that loses its connection names the run as going on and records nothing", %{
      tmp_dir: dir,
      lane: lane,
      tree: tree
    } do
      reply(dir, "lane-gate: run R1 of demo, gate prepush, tree #{tree}, running\nfirst\n", 255)
      Config.put_scoped(:attach_window_ms, 0)

      {out, 255} = remote(["attach", "R1"])

      assert Enum.take(args(dir), -3) == ["demo", "attach", "R1"]
      assert out =~ "first", out
      assert out =~ "goes on", out
      assert out =~ @attach, out
      assert prepush_rows(lane, tree) == []
    end
  end

  # The `ci:` seat `check` within `busy_s`; its `ssh` exits 75 before the start
  # on its first `busy` calls, then answers as the stub above does.
  defp busy_seat(dir, lane, busy, busy_s) do
    File.write!(Path.join(lane, ".gatehouse.exs"), """
    [
      handback: [host: "loop@host", path: "/home/loop/demo", remote: "server"],
      ci: [seats: [check: [host: "gate@check"]], retry_s: 0, busy_s: #{busy_s}]
    ]
    """)

    count = Path.join(dir, "count")
    [_shebang, rest] = String.split(@ssh, "\n", parts: 2)

    File.write!(Path.join(dir, "bin/ssh"), """
    #!/bin/sh
    [ "$1" = "-G" ] && exit 255
    n=$(($(cat '#{count}' 2>/dev/null || echo 0) + 1))
    echo "$n" > '#{count}'
    if [ "$n" -le #{busy} ]; then
      cat > /dev/null
      echo "lagrange-lane-gate: all 2 lane-gate seats of demo are busy: 1 2" >&2
      exit 75
    fi
    #{rest}
    """)
  end

  describe "testing/FR-1457/S1" do
    @describetag scenario: "testing/FR-1457/S1"

    test "a busy then free ci seat runs the gate and gives its status", %{
      tmp_dir: dir,
      lane: lane,
      tree: tree
    } do
      busy_seat(dir, lane, 1, 60)

      reply(
        dir,
        "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as x\nthe host's output\n",
        3
      )

      {out, 3} = remote(["precommit", "--wait"])

      assert out =~ ~r/^ci: check is busy \(.*seats of demo are busy/m, out
      assert out =~ "the host's output", out
      assert File.read!(Path.join(dir, "count")) == "2\n"
      assert Enum.take(args(dir), -3) == ["lagrange-lane-gate", "demo", "precommit"]
    end

    test "a ci seat busy past the bound exits 75 naming its reason", %{tmp_dir: dir, lane: lane} do
      busy_seat(dir, lane, 100, 0)

      {_out, 75} = remote(["precommit", "--wait"])

      assert_received {:mix_shell, :error, [said]}
      assert said =~ ~r/no seat started the run: check: .*busy/, said
    end
  end

  defp detach(dir, gate, id) do
    reply(dir, "lane-gate: run #{id} of demo detached\n")
    {out, 0} = remote([gate, "--detach"])
    out
  end

  defp cancels(dir) do
    for line <- File.read!(Path.join(dir, "args.log")) |> String.split("\n", trim: true),
        [_, id] <- [Regex.run(~r/ demo cancel (\S+)$/, line)],
        do: id
  end

  describe "testing/FR-1506/S1" do
    @describetag scenario: "testing/FR-1506/S1"

    test "a second detach of a branch cancels the first, and a third the second", %{tmp_dir: dir} do
      detach(dir, "prepush", "R1")
      assert cancels(dir) == []

      out = detach(dir, "prepush", "R2")
      assert cancels(dir) == ["R1"]
      assert out =~ "run R1 on loop@host is superseded by R2", out

      detach(dir, "prepush", "R3")
      assert cancels(dir) == ["R1", "R2"]
    end
  end

  describe "testing/FR-1506/S2" do
    @describetag scenario: "testing/FR-1506/S2"

    test "another gate or another branch cancels nothing", %{tmp_dir: dir, lane: lane} do
      detach(dir, "prepush", "R1")
      detach(dir, "precommit", "R2")
      git(~w(checkout -q -b other), lane)
      detach(dir, "prepush", "R3")

      assert cancels(dir) == []
    end
  end

  describe "coding-loop/FR-723" do
    test "a clean lane whose HEAD the mirror already holds still sends a bundle of its tree", %{
      tmp_dir: dir,
      lane: lane,
      tree: tree,
      head: head
    } do
      git(~w(push -q server main), lane)

      reply(
        dir,
        "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as x\nprecommit:\n"
      )

      {out, 0} = remote(["precommit"])

      refute out =~ "bundle failed", out
      assert Enum.take(args(dir), -3) == ["lagrange-lane-gate", "demo", "precommit"]
      bundle = Path.join(dir, "stdin")
      assert File.read!(bundle) =~ ~r/\A# v[23] git bundle/
      mirror = Path.join(dir, "mirror.git")
      # The helper matches exit 0: the mirror holds every commit the bundle needs.
      git(["bundle", "verify", "-q", bundle], mirror)
      assert git(["bundle", "list-heads", bundle], mirror) =~ head
    end
  end

  describe "coding-loop/FR-1503/S5" do
    @describetag scenario: "coding-loop/FR-1503/S5"

    test "a busy seat's refusal keeps its exit status", %{tmp_dir: dir} do
      reply(
        dir,
        "lagrange-lane-gate: all 8 lane-gate seats of demo are busy: 1 2 3 4 5 6 7 8\n",
        75
      )

      {_out, 75} = remote(["precommit"])

      assert_received {:mix_shell, :error, [said]}
      assert said =~ "gatehouse.remote: loop@host refused the run (exit 75: ", said
      assert said =~ "seats of demo are busy", said
    end
  end
end
