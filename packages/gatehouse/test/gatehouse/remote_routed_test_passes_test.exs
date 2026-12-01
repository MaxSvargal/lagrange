defmodule Gatehouse.RemoteRoutedTestPassesTest do
  # protects: testing/FR-1639, a seat's green prepush of the tree this checkout holds records every test key of
  # that tree in the checkout's pass store; a red run, a run on another tree and another gate record none
  # guards: Gatehouse.HeavyRun.Remote.run/2, Gatehouse.HeavyRun.Remote.settle/3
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
    File.mkdir_p!(Path.join(lane, "test"))

    File.write!(
      Path.join(lane, "test/a_test.exs"),
      "defmodule ATest do\n  use ExUnit.Case\nend\n"
    )

    git(~w(add test/a_test.exs), lane)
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

  defp queued(lane, seat, kind) do
    capture_io(fn ->
      send(self(), {:result, Remote.run(%{"root" => lane, "kind" => kind}, seat)})
    end)

    assert_received {:result, result}
    result
  end

  defp passed?(lane) do
    key = Gatehouse.Tests.Closure.key(lane, "test/a_test.exs")
    Gatehouse.Tests.Store.passed?(Gatehouse.Tests.Store.default(lane), key)
  end

  describe "testing/FR-1639/S1" do
    @describetag scenario: "testing/FR-1639/S1"

    test "a green prepush routed from the heavy queue records the tree's test keys",
         %{tmp_dir: dir, lane: lane, seat: seat, tree: tree} do
      refute passed?(lane)
      reply(dir, tree, 0)

      assert {:ran, 0} = queued(lane, seat, "prepush")
      assert passed?(lane)
    end

    test "a settled green detached prepush records the tree's test keys",
         %{lane: lane, seat: seat, tree: tree} do
      capture_io(fn ->
        Remote.settle(seat, lane, [
          "lane-gate: run r1 of demo, gate prepush, tree #{tree}, exit 0"
        ])
      end)

      assert passed?(lane)
    end
  end

  describe "testing/FR-1639/S2" do
    @describetag scenario: "testing/FR-1639/S2"

    test "a red run, a run on another tree and other gates record no test pass",
         %{tmp_dir: dir, lane: lane, seat: seat, tree: tree} do
      reply(dir, tree, 1)
      assert {:ran, 1} = queued(lane, seat, "prepush")

      reply(dir, String.duplicate("0", 40), 0)
      assert {:ran, 0} = queued(lane, seat, "prepush")

      reply(dir, tree, 0)
      assert {:ran, 0} = queued(lane, seat, "step:sobelow")
      assert {:ran, 0} = queued(lane, seat, "mix precommit")

      capture_io(fn ->
        Remote.settle(seat, lane, [
          "lane-gate: run r2 of demo, gate prepush, tree #{tree}, exit 1"
        ])
      end)

      refute passed?(lane)
    end
  end
end
