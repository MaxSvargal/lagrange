defmodule Gatehouse.PrecommitOffloadTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1247 as testing/FR-1616 replaces its rule, a lane's `mix precommit` goes to the gate host first and
  # runs on it on its exact working tree, the host's pass counts locally, a busy or silent host
  # leaves it waiting for its local slot after one line, and GATEHOUSE_LOCAL_ONLY=1 keeps it local

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)
  @label "mix gatehouse.run precommit"

  # The loop host: reads the bundle on stdin, checks it out in a clone of the mirror the way
  # `lagrange-lane-gate` does, prints its tree and what the gate saw, and exits STUB_STATUS.
  @host ~S"""
  #!/bin/sh
  echo "host $*" >> "$STUB_CALLS"
  if [ -n "$STUB_BUSY" ]; then
    echo "lagrange-lane-gate: all 2 lane-gate seats of $2 are busy: seat 1: tree aaaa; seat 2: tree bbbb" >&2
    exit 75
  fi
  if [ -n "$STUB_SILENT" ]; then
    echo "ssh: connect to host $1 port 22: Connection refused" >&2
    exit 255
  fi
  seat="$STUB_SEAT"
  rm -rf "$seat"
  git clone -q --no-checkout "$STUB_MIRROR" "$seat"
  cat > "$seat.bundle"
  ref=$(git -C "$seat" bundle list-heads "$seat.bundle" | awk 'NR == 1 { print $2 }')
  git -C "$seat" fetch -q "$seat.bundle" "+$ref:refs/lane-gate/head" || exit 2
  git -C "$seat" checkout -q --detach refs/lane-gate/head
  echo "lane-gate: seat 1 of $2 runs tree $(git -C "$seat" rev-parse 'HEAD^{tree}') in lagrange-runs.slice as u"
  echo "host gate saw $(cat "$seat/edit.txt" 2>/dev/null || echo nothing) and $(cat "$seat/new.txt" 2>/dev/null || echo nothing)"
  exit "${STUB_STATUS:-0}"
  """

  @ssh ~S"""
  #!/bin/sh
  while [ "${1#-}" != "$1" ]; do shift; shift; done
  target=$1
  shift
  exec "$STUB_BIN/lagrange-lane-gate-host" "$target" $2
  """

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- [{"ssh", @ssh}, {"lagrange-lane-gate-host", @host}] do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    %{lane: lane, mirror: mirror} = lane(dir)

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.heavy_port())},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_GATE_SLOT", nil},
      {"GATEHOUSE_GATE_SLOTS", "1"},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_LOCAL_ONLY", nil},
      {"GATEHOUSE_LOAD_PER_CPU", nil},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_BIN", bin},
      {"STUB_CALLS", Path.join(dir, "calls")},
      {"STUB_MIRROR", mirror},
      {"STUB_SEAT", Path.join(dir, "seat")},
      {"PATH", bin <> ":" <> System.get_env("PATH")}
    ]

    {:ok, env: env, dir: dir, lane: lane}
  end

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

  # A lane whose `server` remote is the host's mirror, holding its one commit, with
  # `edit.txt` changed and `new.txt` added and neither committed.
  defp lane(dir) do
    mirror = Path.join(dir, "mirror.git")
    lane = Path.join(dir, "lane")
    git(~w(init -q --bare --initial-branch=main #{mirror}), dir)
    git(~w(init -q --initial-branch=main #{lane}), dir)

    File.write!(Path.join(lane, ".gatehouse.exs"), """
    [
      handback: [host: "loop@host", path: "/home/loop/prepush/demo", remote: "server"],
      tests: [offload_wait: 1]
    ]
    """)

    File.write!(Path.join(lane, "edit.txt"), "committed\n")
    git(~w(add .gatehouse.exs edit.txt), lane)
    git(~w(commit -q -m base), lane)
    git(["remote", "add", "server", mirror], lane)
    git(~w(push -q server main), lane)
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    File.write!(Path.join(lane, "new.txt"), "a new file\n")
    %{lane: lane, mirror: mirror}
  end

  defp start(context, body, env \\ []) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, ["-e", "Code.require_file(#{inspect(@source)})\n" <> body]},
        {:cd, context.lane},
        {:env, charlists(context.env ++ env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    %{port: port, pid: pid}
  end

  # A process holding the one slot until it reads a line.
  defp holder(context) do
    start(
      context,
      ~s|Gatehouse.GateSlot.hold("mix test.affected", fn -> IO.puts("in"); IO.gets("") end)|
    )
  end

  # A precommit as the alias runs it, its local run printing "local run"; `load` is the five-minute load it reads.
  defp precommit(context, env \\ [], load \\ 0.0) do
    start(
      context,
      """
      Gatehouse.GateSlot.hold(#{inspect(@label)}, fn -> IO.puts("local run") end,
        offload: true, load: fn -> #{load} end, cores: 4)
      """,
      env
    )
  end

  defp charlists(env) do
    Enum.map(env, fn
      {name, nil} -> {to_charlist(name), false}
      {name, value} -> {to_charlist(name), to_charlist(value)}
    end)
  end

  defp release(%{port: port}), do: Port.command(port, "\n")

  # Every line `beam` prints until it exits, and its exit status.
  defp until_exit(%{port: port}, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} -> until_exit(%{port: port}, [line | lines])
      {^port, {:exit_status, status}} -> {Enum.reverse(lines), status}
    after
      30_000 -> flunk("no exit; heard:\n" <> Enum.join(Enum.reverse(lines), "\n"))
    end
  end

  defp heard(%{port: port} = beam, text, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: Enum.reverse([line | lines]), else: heard(beam, text, [line | lines])

      {^port, {:exit_status, status}} ->
        flunk(
          "exited #{status} before saying #{text}; heard:\n" <>
            Enum.join(Enum.reverse(lines), "\n")
        )
    after
      30_000 -> flunk("nothing said #{text}; heard:\n" <> Enum.join(Enum.reverse(lines), "\n"))
    end
  end

  defp calls(dir) do
    case File.read(Path.join(dir, "calls")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp held(context) do
    first = holder(context)
    heard(first, "in")
    first
  end

  describe "testing/FR-1247/S1" do
    @describetag scenario: "testing/FR-1247/S1"

    test "after the wait the run moves to the host, on a tree holding the edit, with the host's status",
         context do
      stash = git(~w(stash list), context.lane)
      first = held(context)
      waiter = precommit(context)

      {lines, status} = until_exit(waiter)
      out = Enum.join(lines, "\n")

      assert status == 0, out
      assert out =~ "gate slot: #{@label} goes to loop@host first; an overflow runs here", out
      assert out =~ "host gate saw the lane's edit and a new file", out
      refute out =~ "local run", out
      assert calls(context.dir) == ["host loop@host demo"]
      assert git(~w(stash list), context.lane) == stash
      assert git(~w(for-each-ref refs/gatehouse), context.lane) == ""
      release(first)
    end

    test "a red gate on the host exits with the host's status and records no pass", context do
      first = held(context)
      waiter = precommit(context, [{"STUB_STATUS", "3"}])

      {lines, status} = until_exit(waiter)

      assert status == 3, Enum.join(lines, "\n")
      assert Enum.any?(lines, &(&1 =~ "host gate saw the lane's edit"))

      assert Gatehouse.Verdicts.fetch(context.lane, Gatehouse.Gates.tree_hash(context.lane)) ==
               nil

      release(first)
    end

    test "an idle machine with a slot free still sends the run to the host first", context do
      {lines, status} = context |> precommit([], 0.0) |> until_exit()
      out = Enum.join(lines, "\n")

      assert status == 0, out
      assert out =~ "gate slot: #{@label} goes to loop@host first", out

      refute out =~ "local run", out
    end

    test "the precommit alias with no arguments is the one that asks the host", context do
      first = held(context)
      waiter = start(context, ~s|Gatehouse.GateSlot.alias("gatehouse.run precommit").([])|)

      {lines, status} = until_exit(waiter)
      out = Enum.join(lines, "\n")

      assert status == 0, out
      assert out =~ "gate slot: #{@label} goes to loop@host first", out
      assert calls(context.dir) == ["host loop@host demo"]
      release(first)
    end
  end

  describe "testing/FR-1247/S1 settings" do
    @describetag scenario: "testing/FR-1247/S1"

    test "the tests section takes the configured wait", context do
      settings = Gatehouse.Tests.Settings.build(context.lane, offload_wait: 60)
      assert %Gatehouse.Tests.Settings{} = settings
    end
  end

  describe "testing/FR-1247/S2" do
    @describetag scenario: "testing/FR-1247/S2"

    test "a pass on the host is the verdict a local precommit of the tree reads", context do
      first = held(context)
      {lines, 0} = context |> precommit() |> until_exit()
      release(first)

      tree = Gatehouse.Gates.tree_hash(context.lane)

      assert Enum.any?(lines, &(&1 =~ "precommit: passed on loop@host for tree #{tree}")),
             Enum.join(lines, "\n")

      assert %{"status" => "ok", "gate" => "precommit", "from" => "loop@host"} =
               Gatehouse.Verdicts.fetch(context.lane, tree, "precommit")
    end

    test "a tree that already passed is not sent again", context do
      first = held(context)
      {_lines, 0} = context |> precommit() |> until_exit()
      waiter = precommit(context)
      heard(waiter, "waits")
      release(first)

      {lines, 0} = until_exit(waiter)
      assert Enum.any?(lines, &(&1 == "local run")), Enum.join(lines, "\n")
      assert length(calls(context.dir)) == 1
    end
  end

  describe "testing/FR-1247/S3" do
    @describetag scenario: "testing/FR-1247/S3"

    for {name, env, reason} <- [
          {"refuses with its seats taken", "STUB_BUSY", "all 2 lane-gate seats of demo are busy"},
          {"does not answer", "STUB_SILENT", "Connection refused"}
        ] do
      test "a host that #{name} prints one line naming the reason, then runs once a local slot frees",
           context do
        first = held(context)
        waiter = precommit(context, [{unquote(env), "1"}])

        [line] =
          heard(waiter, "gate slot: loop@host") |> Enum.filter(&(&1 =~ "gate slot: loop@host"))

        assert line =~ unquote(reason), line
        assert line =~ "#{@label} takes a local slot", line
        refute_receive {_, {:data, {:eol, "local run"}}}, 1_500

        release(first)
        {lines, 0} = until_exit(waiter)
        assert "local run" in lines
        refute Enum.any?(lines, &(&1 =~ "loop@host")), Enum.join(lines, "\n")
        assert length(calls(context.dir)) == 1
      end
    end
  end

  describe "testing/FR-1247/S4" do
    @describetag scenario: "testing/FR-1247/S4"

    test "GATEHOUSE_LOCAL_ONLY=1 asks no host and waits for its local slot", context do
      first = held(context)
      waiter = precommit(context, [{"GATEHOUSE_LOCAL_ONLY", "1"}], 9.5)

      heard(waiter, "waits")
      refute_receive {_, {:data, {:eol, "local run"}}}, 2_500

      release(first)
      {lines, 0} = until_exit(waiter)
      assert "local run" in lines
      assert calls(context.dir) == []
    end
  end

  describe "testing/FR-1616/S3" do
    @describetag scenario: "testing/FR-1616/S3"

    test "a host lost after the run started is asked once more, then the run overflows here",
         context do
      {lines, status} = context |> precommit([{"STUB_STATUS", "255"}]) |> until_exit()
      out = Enum.join(lines, "\n")

      assert status == 0, out
      assert length(calls(context.dir)) == 2, out
      assert out =~ "lost the connection twice; overflow; #{@label} takes a local slot", out
      assert "local run" in lines
    end
  end
end
