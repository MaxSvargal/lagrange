defmodule Mix.Tasks.Gatehouse.WorkdirRecursive do
  @moduledoc false
  use Mix.Task
  @recursive true
  def run(_args), do: :ok
end

defmodule Mix.Tasks.Gatehouse.WorkdirPlain do
  @moduledoc false
  use Mix.Task
  def run(_args), do: :ok
end

defmodule Gatehouse.GatesWorkingDirectoryTest do
  @moduledoc "`testing/FR-1400`: gate code never moves the VM's working directory."
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Gatehouse.{Config, Gates, Step}
  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @ssh ~S"""
  #!/bin/sh
  cat > /dev/null
  sleep 1
  echo "lane-gate: seat 1 of demo runs tree $(cat "$STUB_TREE") in lagrange-runs.slice"
  echo "the gate's output"
  """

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
    File.write!(Path.join(dir, "tree"), git(~w(rev-parse HEAD^{tree}), lane))

    Config.put_scoped(:root, lane)

    Config.put_scoped(:env, %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_TREE" => Path.join(dir, "tree")
    })

    [seat | _] = Remote.seats(lane)
    %{lane: lane, seat: seat}
  end

  @tag scenario: "testing/FR-1400/S1"
  test "a remote run of another checkout leaves the working directory and a relative read alone",
       %{lane: lane, seat: seat} do
    cwd = File.cwd!()
    File.write!(Path.join(lane, "marker.txt"), "x")

    reader =
      Task.async(fn ->
        reads(fn -> File.exists?("mix.exs") and not File.exists?("marker.txt") end, [])
      end)

    capture_io(fn ->
      send(self(), {:result, Remote.run(%{"root" => lane, "kind" => "prepush"}, seat)})
    end)

    send(reader.pid, :stop)

    assert_received {:result, {:ran, _}}
    reads = Task.await(reader)
    assert length(reads) > 20
    assert Enum.all?(reads)
    assert File.cwd!() == cwd
  end

  @tag scenario: "testing/FR-1400/S2"
  test "a step that moves the directory is named and the steps after it start in the root",
       %{tmp_dir: dir} do
    root = File.cwd!()
    elsewhere = Path.join(dir, "elsewhere")
    File.mkdir_p!(elsewhere)
    test = self()

    mover = %Step{
      name: "mover",
      run: fn _argv -> File.cd!(elsewhere) end,
      fix: {:edit, "x"},
      after: []
    }

    later = %Step{
      name: "later",
      run: fn _argv -> send(test, {:cwd, File.cwd!()}) end,
      fix: {:edit, "x"},
      after: ["mover"]
    }

    results = capture_io(fn -> send(test, {:results, Gates.run([mover, later])}) end)
    assert_received {:results, [moved, _later]}

    assert moved.status == :failed
    assert_received {:cwd, ^root}
    assert moved.message =~ "moved the VM's working directory to #{elsewhere}", results
    assert File.cwd!() == root
  end

  @tag scenario: "testing/FR-1400/S2"
  test "a task Mix runs per umbrella child runs as a child process only in an umbrella" do
    umbrella = [apps_path: "apps"]

    assert Gatehouse.Steps.recursive?("gatehouse.workdir_recursive", umbrella)
    refute Gatehouse.Steps.recursive?("gatehouse.workdir_recursive", [])
    refute Gatehouse.Steps.recursive?("gatehouse.workdir_plain", umbrella)
    refute Gatehouse.Steps.recursive?("gatehouse.workdir_missing", umbrella)
  end

  defp reads(check, acc) do
    receive do
      :stop -> acc
    after
      10 -> reads(check, [check.() | acc])
    end
  end
end
