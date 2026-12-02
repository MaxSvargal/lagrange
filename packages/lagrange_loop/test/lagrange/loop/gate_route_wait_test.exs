defmodule Lagrange.Loop.GateRouteWaitTest do
  # protects: a refused remote gate does not fall back to a busier host: the
  # check compares the load per core here and on the refusing seat, waits for
  # the lighter seat up to `route_wait`, and never waits on a lost
  # connection, and a failure here before the send runs here at once
  # (coding-loop/FR-1503).
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Gate, Worktree}

  @gate """
  #!/bin/sh
  echo "$*" >> "$(dirname "$0")/gate.log"
  echo '{"name":"format","status":"passed","findings":[]}'
  exit 0
  """

  # The `mix gatehouse.remote` stand-in: call N answers as the Nth word of
  # `REMOTE_PLAN`, the last word for every call after it.
  @remote """
  #!/bin/sh
  d="$(dirname "$0")"
  echo "$*" >> "$d/remote.log"
  n=$(( $(cat "$d/count" 2>/dev/null || echo 0) + 1 ))
  echo "$n" > "$d/count"
  word=$(echo "$REMOTE_PLAN" | cut -d, -f"$n")
  [ -z "$word" ] && word=$(echo "$REMOTE_PLAN" | awk -F, "{print \\$NF}")
  case "$word" in
    refuse)
      echo "gatehouse.remote: check-178 refused the run (exit 75: all 8 lane-gate seats of product are busy)" >&2
      exit 75 ;;
    lost)
      echo "lane-gate: seat 1 of product runs tree ${REMOTE_TREE:-abc}"
      exit 255 ;;
    compile)
      echo "== Compilation error in file lib/mix/tasks/gatehouse.remote.ex =="
      echo "** (CompileError) lib/mix/tasks/gatehouse.remote.ex:3: undefined function oops/0"
      exit 1 ;;
    *)
      echo "lane-gate: seat 1 of product runs tree ${REMOTE_TREE:-abc}"
      echo "precommit: passed"
      exit 0 ;;
  esac
  """

  defp script!(dir, name, body) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  # The local seat at `load` on 16 CPUs and the remote seat `check-178`
  # answering `remote` as its report.
  defp seats!(dir, load, remote) do
    loadavg = Path.join(dir, "loadavg")
    File.write!(loadavg, "#{load} #{load} #{load} 1/1 1\n")

    report = Path.join(dir, "report.json")
    File.write!(report, JSON.encode!(remote) <> "\n")

    file = Path.join(dir, "heavy-seats.exs")

    File.write!(file, """
    [product: ["check-178": [host: "gate@check", remote: "gate@check:/srv/git/product.git"]]]
    """)

    script!(dir, "bin/ssh", """
    #!/bin/sh
    printf '%s\\n' "$*" >> "#{dir}/ssh.log"
    cat "#{report}"
    """)

    Gatehouse.Config.put_scoped(:env, %{
      "GATEHOUSE_HEAVY_SEATS" => file,
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_LOADAVG" => loadavg,
      "GATEHOUSE_SEAT_CPUS" => "16",
      "GATEHOUSE_LOAD_PER_CPU" => "1.5",
      "XDG_STATE_HOME" => Path.join(dir, "state"),
      "PATH" => Path.join(dir, "bin") <> ":" <> System.get_env("PATH")
    })
  end

  defp report(load),
    do: %{
      "seat" => "check-178",
      "cpus" => 32,
      "load" => load,
      "ceiling" => 48,
      "heavy_seats" => 1,
      "held" => [],
      "queued" => [],
      "durations" => %{}
    }

  # The check's options; the clock records each wait and never sleeps.
  defp opts(dir, env, extra \\ []) do
    test = self()

    [
      command: [script!(dir, "gate.sh", @gate)],
      remote_command: [script!(dir, "remote.sh", @remote)],
      route: true,
      route_sleep: fn ms -> send(test, {:slept, ms}) end,
      env: env
    ] ++ extra
  end

  defp read(dir, name) do
    case File.read(Path.join(dir, name)) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  defp calls(dir), do: dir |> read("remote.log") |> String.split("\n", trim: true) |> length()

  defp slept do
    receive do
      {:slept, ms} -> [ms | slept()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-1503/S1"
  test "a refused gate waits for the lighter host", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, 100, report(18))
    tree = Worktree.snapshot_tree(root)

    env = [{"REMOTE_PLAN", "refuse,green"}, {"REMOTE_TREE", tree}]
    check = Gate.check(root, "precommit", "main", opts(dir, env))

    assert read(dir, "gate.log") == ""
    assert calls(dir) == 2
    assert %{passed: true, seat: "check-178", tree: ^tree} = check
    assert slept() == [60_000]
    log = File.read!(check.log)
    assert log =~ "load per core 6.25 here over 0.56 on check-178", log
    assert log =~ "route: check-178 asked again after 60 s", log
  end

  @tag scenario: "coding-loop/FR-1503/S2"
  test "a lighter local host takes the gate at once", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, 8, report(40))

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_PLAN", "refuse"}]))

    assert calls(dir) <= 1
    assert slept() == []
    assert %{passed: true} = check
    refute Map.has_key?(check, :seat)

    if calls(dir) == 1 do
      assert read(dir, "gate.log") =~ "precommit --base main --json"
      log = File.read!(check.log)
      assert log =~ "route: check-178 refused the run (exit 75); running here", log
      refute log =~ "waiting up to", log
    end
  end

  @tag scenario: "coding-loop/FR-1503/S3"
  test "the wait is bounded", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, 100, report(18))

    check =
      Gate.check(
        root,
        "precommit",
        "main",
        opts(dir, [{"REMOTE_PLAN", "refuse"}], route_wait: 120)
      )

    assert slept() == [60_000, 60_000]
    assert calls(dir) == 3
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert %{passed: true} = check
    refute Map.has_key?(check, :seat)
    log = File.read!(check.log)
    assert log =~ "waiting up to 120 s", log
    assert log =~ "route: the wait for check-178 ended at the bound of 120 s", log
    assert log =~ "running here", log
  end

  @tag scenario: "coding-loop/FR-1503/S4"
  test "a lost connection never waits", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, 100, report(18))

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_PLAN", "lost"}]))

    assert slept() == []
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert %{passed: true} = check
    log = File.read!(check.log)
    assert log =~ "lost the connection after the run started (exit 255); running here", log
    refute log =~ "waiting up to", log
  end

  @tag scenario: "coding-loop/FR-1503/S6"
  test "a failure before the send is not a refusal", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, 100, report(18))

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_PLAN", "compile"}]))

    assert calls(dir) == 1
    assert slept() == []
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert %{passed: true} = check
    refute Map.has_key?(check, :seat)
    log = File.read!(check.log)

    assert log =~
             "route: check-178 not sent: mix gatehouse.remote failed here (exit 1); running here",
           log

    refute log =~ "refused", log

    assert check.route == %{
             "place" => "local",
             "seat" => "check-178",
             "reason" => "check-178 not sent: mix gatehouse.remote failed here (exit 1)"
           }
  end
end
