defmodule Gatehouse.HeavyRun.RemoteSubmitTest do
  # protects: testing/FR-1455, a remote run waits out a busy seat within a bound, passes over an
  # unreachable one, and names each seat's last reason when none started it
  # guards: Gatehouse.HeavyRun.Remote.submit/4
  # `Remote.start/4` packs the tree under `File.cd!/2`, which is global to the VM.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A seat's `ssh`: logs its host per call, then prints and exits as the files
  # `HOST.N` and `HOST.N.exit` say for its Nth call, else `HOST` and `HOST.exit`.
  @ssh ~S"""
  #!/bin/sh
  host=
  prev=
  for a in "$@"; do
    [ "$a" = lagrange-lane-gate ] && host=$prev
    prev=$a
  done
  cat > /dev/null
  printf '%s\n' "$host" >> "$STUB_DIR/calls"
  n=$(grep -cx "$host" "$STUB_DIR/calls")
  base="$STUB_DIR/$host"
  [ -f "$base.$n" ] && base="$base.$n"
  cat "$base" 2>/dev/null
  exit "$(cat "$base.exit" 2>/dev/null || echo 0)"
  """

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
    stub = Path.join(dir, "stub")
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

    File.mkdir_p!(stub)
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), @ssh)
    File.chmod!(Path.join(bin, "ssh"), 0o755)

    Config.put_scoped(:root, lane)

    Config.put_scoped(:env, %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_DIR" => stub
    })

    %{lane: lane, stub: stub, tree: git(~w(rev-parse HEAD^{tree}), lane)}
  end

  defp seat(host), do: %{name: host, host: host, repo: "demo", remote: "server"}

  # What the stub answers `host` on its `n`th call, or on every call without `n`.
  defp answer(stub, host, text, status, n \\ nil) do
    file = Path.join(stub, if(n, do: "#{host}.#{n}", else: host))
    File.write!(file, text)
    File.write!(file <> ".exit", "#{status}\n")
  end

  defp calls(stub) do
    case File.read(Path.join(stub, "calls")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      _ -> []
    end
  end

  defp started(tree, status) do
    """
    lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as lagrange-lane-gate-demo-1
    precommit: ok
    lane-gate: run R1 of demo, gate precommit, tree #{tree}, exit #{status}
    """
  end

  @busy "lagrange-lane-gate: all 2 lane-gate seats of demo are busy: 1 2\n"

  defp submit(seats, lane, opts) do
    me = self()

    out =
      capture_io(fn -> send(me, {:result, Remote.submit(seats, lane, "precommit", opts)}) end)

    assert_received {:result, result}
    {result, out}
  end

  describe "testing/FR-1455/S1" do
    @describetag scenario: "testing/FR-1455/S1"

    test "a busy seat is asked again until it starts the run", %{
      lane: lane,
      stub: stub,
      tree: tree
    } do
      answer(stub, "a@h", @busy, 75, 1)
      answer(stub, "a@h", @busy, 75, 2)
      answer(stub, "a@h", started(tree, 0), 0)

      {result, out} = submit([seat("a@h")], lane, retry_s: 0, busy_s: 60)

      assert {:ran, 0, %{name: "a@h"}} = result
      assert calls(stub) == ["a@h", "a@h", "a@h"]

      waits = for line <- String.split(out, "\n"), line =~ ~r/^ci: a@h is busy \(/, do: line
      assert length(waits) == 2, out
      assert hd(waits) =~ "seats of demo are busy", out
    end
  end

  describe "testing/FR-1455/S2" do
    @describetag scenario: "testing/FR-1455/S2"

    test "a seat busy past the bound gives no run and names its reason", %{
      lane: lane,
      stub: stub
    } do
      answer(stub, "a@h", @busy, 75)

      {result, _out} = submit([seat("a@h")], lane, retry_s: 0, busy_s: 0)

      assert {:unavailable, [reason]} = result
      assert reason =~ ~r/^a@h: .*busy/
      assert calls(stub) == ["a@h"]
    end
  end

  describe "testing/FR-1455/S3" do
    @describetag scenario: "testing/FR-1455/S3"

    test "an unreachable seat is passed over without a wait", %{
      lane: lane,
      stub: stub,
      tree: tree
    } do
      answer(stub, "a@h", "ssh: connect to host a port 22: Operation timed out\n", 255)
      answer(stub, "b@h", started(tree, 0), 0)

      {result, out} = submit([seat("a@h"), seat("b@h")], lane, retry_s: 0, busy_s: 60)

      assert {:ran, 0, %{name: "b@h"}} = result
      assert calls(stub) == ["a@h", "b@h"]
      refute out =~ "is busy", out
    end

    test "a seat that answers busy after it started the run is not asked again", %{
      lane: lane,
      stub: stub,
      tree: tree
    } do
      answer(stub, "a@h", started(tree, 75), 75)

      {result, _out} = submit([seat("a@h")], lane, retry_s: 0, busy_s: 60)

      assert {:ran, 75, %{name: "a@h"}} = result
      assert calls(stub) == ["a@h"]
    end
  end
end
