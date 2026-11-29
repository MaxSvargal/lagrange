defmodule Lagrange.Loop.GateRouteTest do
  # protects: a loop precommit runs on the seat that finishes first: an
  # overloaded loop host sends it to a check host under its ceiling, a
  # refused remote run falls back to the local gate, a green remote run on
  # the check's tree records its verdict, an idle local seat keeps it, and a
  # local precommit leaves its duration (coding-loop/FR-723); the loop's
  # prepush takes the same route with `route: true`, a remote one taking no
  # local heavy seat (coding-loop/FR-729).
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.HeavyRun.Seat
  alias Lagrange.Loop.{Gate, Worktree}

  @gate """
  #!/bin/sh
  echo "$*" >> "$(dirname "$0")/gate.log"
  echo '{"name":"format","status":"passed","findings":[]}'
  exit "${GATE_EXIT:-0}"
  """

  # The `mix gatehouse.remote` stand-in: the host's seat line and the
  # gate's output as `REMOTE_MODE` says.
  @remote """
  #!/bin/sh
  echo "$*" >> "$(dirname "$0")/remote.log"
  case "$REMOTE_MODE" in
    red)
      echo "lane-gate: seat 1 of product runs tree ${REMOTE_TREE:-abc}"
      echo "test failed:"
      echo "  test/a_test.exs:3 expected 1, got 2"
      echo ""
      echo "precommit: 1 failed, 0 skipped: test"
      exit 1 ;;
    stop)
      echo "lane-gate: seat 1 of product runs tree ${REMOTE_TREE:-abc}"
      echo "Finished in 3424.9 seconds (1291.8s async, 2133.1s sync)"
      echo "Failed: 65 tests"
      echo "lane-gate: seat 1 of product ran over its wall time of 3600 s; stopped"
      exit 124 ;;
    green)
      echo "lane-gate: seat 1 of product runs tree ${REMOTE_TREE:-abc}"
      echo "precommit: passed"
      exit 0 ;;
    *)
      echo "gatehouse.remote: check-178 refused the run (exit 75: every seat is held)" >&2
      exit 1 ;;
  esac
  """

  defp script!(dir, name, body) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  # A seat setup: the local load and CPUs, the remote seat's report, the
  # seat history rows, and the environment `Gatehouse.HeavyRun` reads.
  defp seats!(dir, opts) do
    load = Path.join(dir, "loadavg")
    File.write!(load, "#{opts[:load]} #{opts[:load]} #{opts[:load]} 1/1 1\n")

    report = Path.join(dir, "report.json")
    File.write!(report, JSON.encode!(opts[:remote]) <> "\n")

    file = Path.join(dir, "heavy-seats.exs")

    File.write!(file, """
    [product: ["check-178": [host: "gate@check", remote: "gate@check:/srv/git/product.git"]]]
    """)

    script!(dir, "bin/ssh", """
    #!/bin/sh
    printf '%s\\n' "$*" >> "#{dir}/ssh.log"
    cat "#{report}"
    """)

    state = Path.join(dir, "state")
    rows = Keyword.get(opts, :history, [])

    if rows != [] do
      File.mkdir_p!(Path.join(state, "gatehouse"))

      File.write!(
        Path.join(state, "gatehouse/seat-history.tsv"),
        Enum.map(rows, fn {kind, s} -> "#{kind}\t#{s}\t0\t\t1\n" end)
      )
    end

    Gatehouse.Config.put_scoped(:env, %{
      "GATEHOUSE_HEAVY_SEATS" => file,
      "GATEHOUSE_LOCAL_ONLY" => opts[:local_only],
      "GATEHOUSE_CHECKS" => opts[:checks] || "anywhere",
      "GATEHOUSE_LOADAVG" => load,
      "GATEHOUSE_SEAT_CPUS" => "16",
      "GATEHOUSE_LOAD_PER_CPU" => "1.5",
      "XDG_STATE_HOME" => state,
      "PATH" => Path.join(dir, "bin") <> ":" <> System.get_env("PATH")
    })
  end

  defp report(load, ceiling, durations \\ %{}),
    do: %{
      "seat" => "check-178",
      "cpus" => 32,
      "load" => load,
      "ceiling" => ceiling,
      "heavy_seats" => 1,
      "held" => [],
      "queued" => [],
      "durations" => durations
    }

  defp opts(dir, env) do
    [
      command: [script!(dir, "gate.sh", @gate)],
      remote_command: [script!(dir, "remote.sh", @remote)],
      route: true,
      env: env
    ]
  end

  defp read(dir, name) do
    case File.read(Path.join(dir, name)) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  @overloaded [load: 47, remote: %{}]

  @tag scenario: "coding-loop/FR-723/S1"
  test "an overloaded loop host sends the gate to the check host", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, Keyword.put(@overloaded, :remote, report(14, 48)))

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_MODE", "red"}]))

    assert read(dir, "remote.log") =~ "precommit --seat check-178"
    assert read(dir, "gate.log") == ""
    assert %{passed: false, failing: ["test"], seat: "check-178"} = check
    assert [%{step: "test", message: message}] = check.findings
    assert message =~ "test/a_test.exs:3 expected 1, got 2"
    [first | _] = check.log |> File.read!() |> String.split("\n")
    assert first =~ ~r/^route mix precommit: .*-> check-178/
  end

  @tag scenario: "coding-loop/FR-803/S1"
  test "a routed run stopped at its wall carries the route's prediction", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    known = %{"mix precommit" => %{"seconds" => 219, "samples" => 5, "source" => "history"}}
    seats!(dir, Keyword.put(@overloaded, :remote, report(14, 48, known)))

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_MODE", "stop"}]))

    assert %{environment: :wall_time, seat: "check-178", exit: 124} = check
    assert check.stop == %{wall: 3600, tests: "3424.9", route: "219 s"}
  end

  @tag scenario: "coding-loop/FR-723/S2"
  test "a local-only run never asks a seat", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    seats!(
      dir,
      @overloaded |> Keyword.put(:remote, report(14, 48)) |> Keyword.put(:local_only, "1")
    )

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_MODE", "red"}]))

    assert %{passed: true} = check
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert read(dir, "remote.log") == ""
    assert read(dir, "ssh.log") == ""
  end

  @tag scenario: "coding-loop/FR-723/S3"
  test "a refused remote run falls back to the local gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, Keyword.put(@overloaded, :remote, report(14, 48)))

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_MODE", "refuse"}]))

    assert read(dir, "remote.log") =~ "precommit --seat check-178"
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert %{passed: true} = check
    refute Map.has_key?(check, :seat)
    log = File.read!(check.log)
    assert log =~ "check-178 refused the run"
    assert log =~ "running here"
  end

  @tag scenario: "coding-loop/FR-723/S4"
  test "a green remote run records the tree's verdict", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, Keyword.put(@overloaded, :remote, report(14, 48)))
    tree = Worktree.snapshot_tree(root)

    env = [{"REMOTE_MODE", "green"}, {"REMOTE_TREE", tree}]
    check = Gate.check(root, "precommit", "main", opts(dir, env))

    assert %{passed: true, seat: "check-178", tree: ^tree} = check
    assert read(dir, "gate.log") == ""

    assert %{"status" => "ok", "seat" => "check-178"} =
             Gatehouse.Verdicts.fetch(root, tree, "precommit")
  end

  @tag scenario: "coding-loop/FR-723/S5"
  test "an idle local seat keeps the gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    duration = %{"mix precommit" => %{"seconds" => 600, "samples" => 3, "source" => "history"}}

    seats!(dir,
      load: 2,
      remote: report(1, 48, duration),
      history: List.duplicate({"mix precommit", 600}, 3) ++ List.duplicate({"transport", 60}, 3)
    )

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_MODE", "green"}]))

    assert %{passed: true} = check
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert read(dir, "remote.log") == ""
    assert File.read!(check.log) =~ ~r/^route mix precommit: .*-> local/
  end

  # A precommit takes a lane-gate seat on the check host, never its heavy
  # queue (testing/FR-935): the prepushes held and queued there do not delay
  # it (dev1 gate logs of 2026-11-21: "check-178 4006 s ... 2 held, 3 queued").
  @tag scenario: "coding-loop/FR-723/S5"
  test "the check host's heavy queue does not count against a precommit", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    durations = %{
      "mix precommit" => %{"seconds" => 300, "samples" => 3, "source" => "history"},
      "prepush" => %{"seconds" => 1200, "samples" => 3, "source" => "history"}
    }

    busy = %{
      report(10, 48, durations)
      | "held" => [
          %{"kind" => "prepush", "elapsed" => 0},
          %{"kind" => "prepush", "elapsed" => 0}
        ],
        "queued" => List.duplicate(%{"kind" => "prepush"}, 3)
    }

    seats!(dir,
      load: 2,
      remote: busy,
      history: List.duplicate({"mix precommit", 600}, 3) ++ List.duplicate({"transport", 4}, 3)
    )

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_MODE", "green"}]))

    assert %{passed: true, seat: "check-178"} = check
    assert read(dir, "gate.log") == ""
    [first | _] = check.log |> File.read!() |> String.split("\n")
    assert first =~ "check-178 300 s + transport 4 s = 304 s (2 held, 3 queued", first
    assert first =~ ~r/-> check-178$/, first
  end

  @tag scenario: "coding-loop/FR-723/S6"
  test "a local precommit leaves its duration, a remote one none", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, load: 2, remote: report(60, 48))

    assert %{passed: true} = Gate.check(root, "precommit", "main", opts(dir, []))
    assert [%{"kind" => "mix precommit", "exit" => 0}] = Seat.history()

    # The report cache of this process would answer the first report again.
    Process.delete({Gatehouse.HeavyRun.Remote, :report, "check-178"})
    seats!(dir, Keyword.put(@overloaded, :remote, report(14, 48)))
    env = [{"REMOTE_MODE", "green"}]

    assert %{passed: true, seat: "check-178"} =
             Gate.check(root, "precommit", "main", opts(dir, env))

    assert [%{"kind" => "mix precommit"}] = Seat.history()
  end

  # The loop host of 2026-11-21: a prepush held its heavy seat and others
  # queued behind it for over an hour, while check-178 would finish one in
  # 1200 s (coding-loop/FR-729).
  defp loaded_loop_host!(dir) do
    durations = %{"prepush" => %{"seconds" => 1200, "samples" => 3, "source" => "history"}}

    seats!(dir,
      load: 2,
      remote: report(10, 48, durations),
      history: List.duplicate({"prepush", 1500}, 3) ++ List.duplicate({"transport", 4}, 3)
    )

    queue = Gatehouse.HeavyRun.Queue.dir()
    File.mkdir_p!(queue)
    now = System.os_time(:microsecond)

    tickets =
      [%{"id" => "held-1", "state" => "running", "admitted" => now}] ++
        for n <- 1..2, do: %{"id" => "queued-#{n}", "state" => "queued"}

    for {ticket, n} <- Enum.with_index(tickets) do
      Gatehouse.HeavyRun.Queue.Tickets.write(
        queue,
        Map.merge(ticket, %{"kind" => "prepush", "enqueued" => now + n})
      )
    end

    queue
  end

  @tag scenario: "coding-loop/FR-729/S1"
  test "a staging prepush on a loaded loop host goes to the check host", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    queue = loaded_loop_host!(dir)
    tree = Worktree.snapshot_tree(root)

    env = [{"REMOTE_MODE", "green"}, {"REMOTE_TREE", tree}]
    check = Gate.check(root, "prepush", "main", opts(dir, env))

    assert read(dir, "remote.log") =~ "prepush --seat check-178"
    # The local gate, which takes a local heavy seat, never ran, and no
    # ticket joined the local heavy queue.
    assert read(dir, "gate.log") == ""
    assert queue |> Path.join("*.json") |> Path.wildcard() |> length() == 3
    assert %{passed: true, seat: "check-178", tree: ^tree} = check

    assert %{"status" => "ok", "seat" => "check-178"} =
             Gatehouse.Verdicts.fetch(root, tree, "prepush")

    [first | _] = check.log |> File.read!() |> String.split("\n")
    assert first =~ ~r/^route prepush: .*-> check-178$/, first
    # A remote run leaves the local prepush duration alone.
    assert Enum.all?(Seat.history(), &(&1["kind"] in ["prepush", "transport"]))
    assert length(Seat.history()) == 6
  end

  @tag scenario: "coding-loop/FR-729/S1"
  test "a prepush stays local without route: true or with GATEHOUSE_LOCAL_ONLY", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    loaded_loop_host!(dir)

    unrouted = Keyword.delete(opts(dir, [{"REMOTE_MODE", "green"}]), :route)
    assert %{passed: true} = check = Gate.check(root, "prepush", "main", unrouted)
    refute Map.has_key?(check, :seat)
    assert read(dir, "remote.log") == ""

    Gatehouse.Config.put_scoped(
      :env,
      Map.put(Gatehouse.Config.override(:env), "GATEHOUSE_LOCAL_ONLY", "1")
    )

    assert %{passed: true} = Gate.check(root, "prepush", "main", opts(dir, []))
    assert read(dir, "remote.log") == ""
    assert read(dir, "ssh.log") == ""
    assert read(dir, "gate.log") =~ ~r/(prepush --base main --json\n){2}/
  end

  @tag scenario: "coding-loop/FR-729/S2"
  test "a refused remote prepush runs locally", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    loaded_loop_host!(dir)

    check = Gate.check(root, "prepush", "main", opts(dir, [{"REMOTE_MODE", "refuse"}]))

    assert read(dir, "remote.log") =~ "prepush --seat check-178"
    assert read(dir, "gate.log") =~ "prepush --base main --json"
    assert %{passed: true} = check
    refute Map.has_key?(check, :seat)
    [first | rest] = check.log |> File.read!() |> String.split("\n")
    assert first =~ ~r/^route prepush: .*-> check-178$/, first
    rest = Enum.join(rest, "\n")
    assert rest =~ "check-178 refused the run"
    assert rest =~ "route: check-178 refused the run (exit 1); running here"
    # A local prepush's time includes its heavy-seat wait: not a duration.
    assert length(Seat.history()) == 6
  end

  # The remote client of coding-loop/FR-824: call N answers as the Nth word of
  # `REMOTE_PLAN`, each call, the ready check and the dependency compile
  # appended to calls.log in order.
  @planned """
  #!/bin/sh
  d="$(dirname "$0")"
  echo "remote $*" >> "$d/calls.log"
  n=$(( $(cat "$d/count" 2>/dev/null || echo 0) + 1 ))
  echo "$n" > "$d/count"
  case "$(echo "$REMOTE_PLAN" | cut -d, -f"$n")" in
    missing)
      echo '** (Mix) The task "gatehouse.remote" could not be found'
      exit 1 ;;
    lock)
      echo "lock mismatch: the dependency is out of date"
      exit 1 ;;
    floor)
      echo "lagrange-lane-gate: 8 idle cores of 32, below the floor of 10"
      exit 1 ;;
    lost)
      echo "lane-gate: seat 1 of product runs tree ${REMOTE_TREE:-abc}"
      exit 255 ;;
    *)
      echo "lane-gate: seat 1 of product runs tree ${REMOTE_TREE:-abc}"
      echo "precommit: passed"
      exit 0 ;;
  esac
  """

  defp scripted_opts(dir, env) do
    calls = Path.join(dir, "calls.log")

    Keyword.merge(opts(dir, env),
      remote_command: [script!(dir, "planned.sh", @planned)],
      deps_command: [
        script!(dir, "deps.sh", "#!/bin/sh\necho \"deps $*\" >> #{calls}\n"),
        "deps.compile"
      ],
      ready: [
        cmd: fn argv, _dir, _env ->
          File.write!(calls, "ready #{Enum.join(argv, " ")}\n", [:append])
          {"", 0}
        end
      ]
    )
  end

  # The calls from the first remote call on, by their first word.
  defp calls(dir) do
    dir
    |> read("calls.log")
    |> String.split("\n", trim: true)
    |> Enum.drop_while(&(not String.starts_with?(&1, "remote ")))
    |> Enum.map(&hd(String.split(&1)))
  end

  @tag scenario: "coding-loop/FR-824/S1"
  test "a missing remote task is retried after the worktree is made ready", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, Keyword.put(@overloaded, :remote, report(14, 48)))
    tree = Worktree.snapshot_tree(root)

    env = [{"REMOTE_PLAN", "missing,green"}, {"REMOTE_TREE", tree}]
    check = Gate.check(root, "precommit", "main", scripted_opts(dir, env))

    assert calls(dir) == ["remote", "ready", "deps", "remote"]
    assert read(dir, "calls.log") =~ "deps deps.compile"
    assert read(dir, "gate.log") == ""
    assert %{passed: true, seat: "check-178", tree: ^tree} = check
    assert check.route == %{"place" => "remote", "seat" => "check-178", "reason" => nil}
  end

  @tag scenario: "coding-loop/FR-824/S2"
  test "a second local refusal is named, not blamed on the seat", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, Keyword.put(@overloaded, :remote, report(14, 48)))

    check =
      Gate.check(root, "precommit", "main", scripted_opts(dir, [{"REMOTE_PLAN", "lock,lock"}]))

    assert calls(dir) == ["remote", "ready", "deps", "remote"]
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert %{passed: true} = check
    refute Map.has_key?(check, :seat)
    log = File.read!(check.log)

    assert log =~
             "route: not ready here: lock mismatch: the dependency is out of date; running here"

    refute log =~ "check-178 refused the run"

    assert check.route == %{
             "place" => "local",
             "seat" => nil,
             "reason" => "not ready here: lock mismatch: the dependency is out of date"
           }
  end

  @tag scenario: "coding-loop/FR-824/S3"
  test "a seat's refusal and a kept-local run record their reasons", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    loaded_loop_host!(dir)

    refused = Gate.check(root, "prepush", "main", scripted_opts(dir, [{"REMOTE_PLAN", "floor"}]))

    assert calls(dir) == ["remote"]
    assert read(dir, "gate.log") =~ "prepush --base main --json"
    assert %{"place" => "local", "seat" => "check-178", "reason" => reason} = refused.route
    assert reason =~ "check-178 refused the run"
    assert reason =~ "below the floor of 10"

    Process.delete({Gatehouse.HeavyRun.Remote, :report, "check-178"})

    script!(
      dir,
      "bin/ssh",
      "#!/bin/sh\necho 'ssh: connect to host check port 22: timed out' >&2\nexit 255\n"
    )

    kept = Gate.check(root, "prepush", "main", scripted_opts(dir, []))

    assert Enum.count(calls(dir), &(&1 == "remote")) == 1
    assert %{"place" => "local", "seat" => nil, "reason" => reason} = kept.route
    assert reason =~ "check-178 not answering"
  end

  @tag scenario: "coding-loop/FR-824/S1"
  test "each gate_run event holds the check's route", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    route = %{"place" => "remote", "seat" => "check-178", "reason" => nil}
    routed = fn d, _gate, _base, _opts -> Map.put(check(d), :route, route) end

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: routed)

    assert [_ | _] = runs = events(loop, "gate_run")
    assert Enum.all?(runs, &(&1.data["route"] == route))

    {{:ok, :converged, loop}, _script} =
      run_loop(
        repo!(Path.join(dir, "two"), %{"c" => %{tasks: tasks(["1.1 One"])}}),
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}]
      )

    here = %{"place" => "local", "seat" => nil, "reason" => nil}
    assert Enum.all?(events(loop, "gate_run"), &(&1.data["route"] == here))
  end

  # coding-loop/FR-1891: an agents-only host. The idle local seat of FR-723/S5
  # would keep the gate; `checks: :gate_host` sends it to the seat anyway.
  @idle_seats [
    load: 2,
    remote:
      Map.merge(
        %{"seat" => "check-178", "cpus" => 32, "load" => 1, "ceiling" => 48, "heavy_seats" => 1},
        %{
          "held" => [],
          "queued" => [],
          "durations" => %{
            "mix precommit" => %{"seconds" => 600, "samples" => 3, "source" => "history"}
          }
        }
      ),
    history: List.duplicate({"mix precommit", 600}, 3) ++ List.duplicate({"transport", 60}, 3)
  ]

  @no_wait [seat_wait: [sleep: &__MODULE__.no_sleep/1, every_ms: 1000, bound_ms: 600_000]]

  def no_sleep(_ms), do: :ok

  @tag scenario: "coding-loop/FR-1891/S1"
  test "an agents-only host sends the gate to the seat when the local estimate wins", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, Keyword.put(@idle_seats, :checks, "gate_host"))
    tree = Worktree.snapshot_tree(root)

    env = [{"REMOTE_MODE", "green"}, {"REMOTE_TREE", tree}]
    check = Gate.check(root, "precommit", "main", opts(dir, env))

    assert %{passed: true, seat: "check-178"} = check
    assert read(dir, "gate.log") == ""
    assert File.read!(check.log) =~ ~r/^route mix precommit: .*-> check-178 \(checks: :gate_host/
    assert check.route == %{"place" => "remote", "seat" => "check-178", "reason" => nil}
  end

  @tag scenario: "coding-loop/FR-1891/S2"
  test "an agents-only host waits on a refusing seat and never runs here", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, Keyword.put(@idle_seats, :checks, "gate_host"))
    tree = Worktree.snapshot_tree(root)

    env = [{"REMOTE_PLAN", "floor,floor,green"}, {"REMOTE_TREE", tree}]

    check =
      Gate.check(root, "precommit", "main", Keyword.merge(scripted_opts(dir, env), @no_wait))

    assert calls(dir) == ["remote", "remote", "remote"]
    assert read(dir, "gate.log") == ""
    assert %{passed: true, seat: "check-178"} = check
    refute File.read!(check.log) =~ "running here"
  end

  @tag scenario: "coding-loop/FR-1891/S3"
  test "an agents-only host fails loud after two lost retries, naming the seat", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, Keyword.put(@idle_seats, :checks, "gate_host"))

    env = [{"REMOTE_PLAN", "lost,lost,lost,green"}]

    check =
      Gate.check(root, "precommit", "main", Keyword.merge(scripted_opts(dir, env), @no_wait))

    assert calls(dir) == ["remote", "remote", "remote"]
    assert read(dir, "gate.log") == ""
    assert %{passed: false, environment: :unreachable, exit: 75} = check
    assert check.fix =~ "check-178 lost the connection"
    assert check.fix =~ "2 retries spent; checks: :gate_host, the run does not run here"
    assert %{"place" => "remote", "seat" => "check-178"} = check.route
  end

  @tag scenario: "coding-loop/FR-1891/S4"
  test "the default host keeps the local seat the estimate picks", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seats!(dir, @idle_seats)

    check = Gate.check(root, "precommit", "main", opts(dir, [{"REMOTE_MODE", "green"}]))

    assert %{passed: true} = check
    assert read(dir, "gate.log") =~ "precommit --base main --json"
    assert read(dir, "remote.log") == ""
    assert File.read!(check.log) =~ ~r/^route mix precommit: .*-> local$/m
  end
end
