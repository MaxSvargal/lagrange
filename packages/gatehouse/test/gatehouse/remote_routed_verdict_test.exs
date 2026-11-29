defmodule Gatehouse.RemoteRoutedVerdictTest do
  # protects: testing/FR-1487, a green whole gate a seat ran attached on the tree this end sent records that tree's
  # verdict, as a detached run's settle does, so the loop's staging verdict sees a routed pass; a red run, a run on
  # another tree and a step run record none
  # guards: Gatehouse.HeavyRun.Remote.run/2, Gatehouse.HeavyRun.Remote.start/4
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The seat's `ssh`: drains its stdin, prints STUB_REPLY and exits STUB_EXIT.
  @ssh ~S"""
  #!/bin/sh
  cat > /dev/null
  cat "$STUB_REPLY"
  exit "$(cat "$STUB_EXIT" 2>/dev/null || echo 0)"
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
      "STUB_REPLY" => Path.join(dir, "reply"),
      "STUB_EXIT" => Path.join(dir, "exit")
    })

    [seat | _] = Remote.seats(lane)

    %{
      lane: lane,
      seat: seat,
      tree: git(~w(rev-parse HEAD^{tree}), lane),
      head: git(~w(rev-parse HEAD), lane)
    }
  end

  defp reply(dir, tree, status) do
    File.write!(Path.join(dir, "reply"), """
    lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as lagrange-lane-gate-demo-1
    the gate's output
    precommit:
    prepush:
    """)

    File.write!(Path.join(dir, "exit"), "#{status}\n")
  end

  defp rows(lane, gate, tree),
    do: for(%{"gate" => ^gate, "tree" => ^tree} = row <- Gatehouse.Verdicts.all(lane), do: row)

  defp queued(lane, seat, kind) do
    capture_io(fn ->
      send(self(), {:result, Remote.run(%{"root" => lane, "kind" => kind}, seat)})
    end)

    assert_received {:result, result}
    result
  end

  describe "testing/FR-1487/S1" do
    @describetag scenario: "testing/FR-1487/S1"

    test "a green prepush routed from the heavy queue records its tree's verdict and the HEAD's pass",
         %{tmp_dir: dir, lane: lane, seat: seat, tree: tree, head: head} do
      reply(dir, tree, 0)

      assert {:ran, 0} = queued(lane, seat, "prepush")

      assert [%{"status" => "ok", "seat" => "loop@host"}] = rows(lane, "prepush", tree)
      assert Gatehouse.Gates.passed?("prepush", head, lane)
    end

    test "an attached green precommit records its tree's verdict",
         %{tmp_dir: dir, lane: lane, seat: seat, tree: tree} do
      reply(dir, tree, 0)

      capture_io(fn -> send(self(), {:result, Remote.start(seat, lane, "precommit")}) end)
      assert_received {:result, {:ran, 0}}

      assert [%{"status" => "ok"}] = rows(lane, "precommit", tree)
    end
  end

  describe "testing/FR-1487/S2" do
    @describetag scenario: "testing/FR-1487/S2"

    test "a red run, a run on another tree and a step run record no verdict",
         %{tmp_dir: dir, lane: lane, seat: seat, tree: tree, head: head} do
      reply(dir, tree, 1)
      assert {:ran, 1} = queued(lane, seat, "prepush")

      reply(dir, String.duplicate("0", 40), 0)
      assert {:ran, 0} = queued(lane, seat, "prepush")

      reply(dir, tree, 0)
      assert {:ran, 0} = queued(lane, seat, "step:sobelow")

      assert rows(lane, "prepush", tree) == []
      assert Enum.all?(Gatehouse.Verdicts.all(lane), &(&1["tree"] != tree))
      refute Gatehouse.Gates.passed?("prepush", head, lane)
    end
  end
end
