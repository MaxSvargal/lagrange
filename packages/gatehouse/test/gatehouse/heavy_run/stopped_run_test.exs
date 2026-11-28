defmodule Gatehouse.HeavyRun.StoppedRunTest do
  # protects: gates/FR-077, a gate stopped by SIGTERM halts 143, and a routed run is green only with its step
  # table: a stopped run or an exit 0 before the table is red, named stopped, and records no pass
  # guards: Gatehouse.Gates.main/3, Gatehouse.HeavyRun.Remote.run/2
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  # The seat's `ssh`: drains its stdin, prints STUB_REPLY and exits STUB_EXIT.
  @ssh ~S"""
  #!/bin/sh
  cat > /dev/null
  cat "$STUB_REPLY"
  exit "$(cat "$STUB_EXIT" 2>/dev/null || echo 0)"
  """

  # A precommit whose one step says it started and waits on a stdin nothing writes.
  @gate """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Gatehouse.Config.put_override(:disk_free_bytes, 1_000_000_000_000)

  defmodule Gate do
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "slow",
          run: fn _ ->
            IO.puts("step in")
            IO.gets("")
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end

  Gatehouse.Config.put_override(:root, File.cwd!())
  Gatehouse.Gates.main(:precommit, gates: Gate)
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
      dir: dir,
      lane: lane,
      seat: seat,
      tree: git(~w(rev-parse HEAD^{tree}), lane),
      head: git(~w(rev-parse HEAD), lane)
    }
  end

  defp reply(dir, text, status) do
    File.write!(Path.join(dir, "reply"), text)
    File.write!(Path.join(dir, "exit"), "#{status}\n")
  end

  defp seat_line(tree),
    do:
      "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as lagrange-lane-gate-demo-1\n"

  defp routed(lane, seat) do
    out =
      capture_io(fn ->
        send(
          self(),
          {:result, Remote.run(%{"root" => lane, "kind" => "prepush", "id" => "H1"}, seat)}
        )
      end)

    assert_received {:result, result}
    {result, out}
  end

  defp no_pass(lane, tree, head) do
    assert Enum.all?(Gatehouse.Verdicts.all(lane), &(&1["tree"] != tree))
    refute Gatehouse.Gates.passed?("prepush", head, lane)
  end

  defp gate_beam(dir) do
    gate = Path.join(dir, "gate")
    File.mkdir_p!(gate)
    {_, 0} = System.cmd("git", ~w(init -b main -q), cd: gate)
    File.write!(Path.join(gate, ".git/info/exclude"), "*\n")

    env =
      for {name, value} <- [
            {"XDG_STATE_HOME", dir},
            {"GATEHOUSE_HEAVY_RUN", nil},
            {"GATEHOUSE_HOST_HEAVY_RUNS", "0"},
            {"GATEHOUSE_TEST_PASSES", nil}
          ],
          do: {to_charlist(name), if(value, do: to_charlist(value), else: false)}

    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path ++ ["-e", @gate]},
        {:cd, gate},
        {:env, env}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    {port, pid}
  end

  defp until_exit(port, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} -> until_exit(port, [line | lines])
      {^port, {:exit_status, status}} -> {status, Enum.reverse(lines)}
    after
      60_000 -> flunk("no exit:\n" <> Enum.join(Enum.reverse(lines), "\n"))
    end
  end

  defp heard(port, text, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: :ok, else: heard(port, text, [line | lines])

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before #{text}:\n" <> Enum.join(Enum.reverse(lines), "\n"))
    after
      60_000 -> flunk("nothing said #{text}:\n" <> Enum.join(Enum.reverse(lines), "\n"))
    end
  end

  describe "gates/FR-077/S1" do
    @describetag scenario: "gates/FR-077/S1"

    test "a gate that receives SIGTERM before its last step halts with 143 and says so",
         %{dir: dir} do
      {port, pid} = gate_beam(dir)
      heard(port, "step in")

      {_, 0} = System.cmd("kill", ["-TERM", to_string(pid)])

      {status, lines} = until_exit(port)
      assert status == 143, Enum.join(lines, "\n")
      assert Enum.any?(lines, &(&1 =~ "precommit: stopped by SIGTERM")), Enum.join(lines, "\n")
    end

    test "a routed run whose gate was stopped is red, named stopped, and records no pass",
         %{dir: dir, lane: lane, seat: seat, tree: tree, head: head} do
      reply(dir, seat_line(tree) <> "prepush: stopped by SIGTERM before its last step\n", 143)

      {result, out} = routed(lane, seat)

      assert {:ran, 143} = result

      assert out =~ "heavy run H1: loop@host (loop@host) stopped before the gate's step table",
             out

      no_pass(lane, tree, head)
    end
  end

  describe "gates/FR-077/S2" do
    @describetag scenario: "gates/FR-077/S2"

    test "a transport that exits 0 before the step table is red and records no pass",
         %{dir: dir, lane: lane, seat: seat, tree: tree, head: head} do
      reply(dir, seat_line(tree) <> "[notice] SIGTERM received - shutting down\n", 0)

      {result, out} = routed(lane, seat)

      assert {:ran, 1} = result
      assert out =~ "stopped before the gate's step table (exit 0); no pass is recorded", out
      no_pass(lane, tree, head)
    end

    test "an exit 0 after the step table is green and records the pass",
         %{dir: dir, lane: lane, seat: seat, tree: tree, head: head} do
      reply(dir, seat_line(tree) <> "\nprepush:\n  one  passed\n", 0)

      assert {{:ran, 0}, _out} = routed(lane, seat)
      assert Gatehouse.Gates.passed?("prepush", head, lane)
    end
  end
end
