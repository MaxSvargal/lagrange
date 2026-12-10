defmodule Gatehouse.HeavyRunRemoteTest do
  # protects: testing/FR-1835, a gate run sent to the gate host carries --keep-going under GATEHOUSE_KEEP_GOING=1 and a
  # step's --files
  # guards: Gatehouse.HeavyRun.Remote, Mix.Tasks.Gatehouse.Remote
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @ssh ~S"""
  #!/bin/sh
  echo "$*" >> "$STUB_ARGS"
  cat > /dev/null
  echo "lane-gate: run R1 of demo detached"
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

    git(~w(add .gatehouse.exs), lane)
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

    env = %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_KEEP_GOING" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_ARGS" => Path.join(dir, "args")
    }

    Config.put_scoped(:env, env)
    %{env: env}
  end

  defp gate_call(dir) do
    dir
    |> Path.join("args")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.find(&(&1 =~ "lagrange-lane-gate demo "))
  end

  defp remote(args) do
    capture_io(fn ->
      try do
        Remote.run(args)
      catch
        :exit, {:shutdown, _status} -> :ok
      end
    end)
  end

  describe "testing/FR-1835/S1" do
    @describetag scenario: "testing/FR-1835/S1"

    test "GATEHOUSE_KEEP_GOING=1 sends --keep-going with the gate", %{tmp_dir: dir, env: env} do
      Config.put_scoped(:env, Map.put(env, "GATEHOUSE_KEEP_GOING", "1"))

      remote(["prepush", "--detach"])

      assert gate_call(dir) =~ ~r/lagrange-lane-gate demo prepush .*--keep-going/
    end

    test "without it the gate goes as before", %{tmp_dir: dir} do
      remote(["prepush", "--detach"])

      refute gate_call(dir) =~ "--keep-going"
    end
  end

  describe "testing/FR-1835/S2" do
    @describetag scenario: "testing/FR-1835/S2"

    test "a step's --files reach the lane-gate call", %{tmp_dir: dir} do
      remote(["step:format", "--files", "lib/a.ex", "--detach"])

      assert gate_call(dir) =~ ~r/lagrange-lane-gate demo step:format .*--files lib\/a\.ex/
    end
  end
end
