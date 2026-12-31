defmodule Lagrange.Loop.GateRouteCompileTest do
  # protects: while the loop host's load per core is over its route floor, a
  # routed gate boots no Mix in the worktree: the worktree's tree goes to the
  # seat as one bundle, so the dependency fetch, the compile and the gate run
  # there; at or under the floor the gate routes through `mix gatehouse.remote`
  # as before, and a compile error on the seat is a red, not a refusal
  # (coding-loop/FR-764). On a host whose `mix` is the `lagrange-mix` shim the
  # gate never starts a nested `mix gatehouse.remote` the shim would send to a
  # seat that has no seat of its own (coding-loop/FR-764/S4).
  use Lagrange.Loop.Case,
    async: false,
    reason: "the bundle is packed under File.cd! to the worktree, which changes the process cwd"

  alias Lagrange.Loop.{Gate, Worktree}

  # Every Mix entry the check has: the local gate, the remote client, the
  # retry's dependency compile and the ready check. Each call is recorded
  # with the directory it ran in.
  @mix """
  #!/bin/sh
  echo "$(pwd) $*" >> "$(dirname "$0")/mix.log"
  case "$1" in
    gatehouse.remote)
      echo "lane-gate: seat 1 of product runs tree abc"
      echo "precommit: passed" ;;
    *)
      echo '{"name":"format","status":"passed","findings":[]}' ;;
  esac
  exit 0
  """

  defp script!(dir, name, body) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  # The seat `check-178`, whose mirror is a bare repository holding `main`,
  # and an `ssh` that answers a report call with `report` and a lane-gate run
  # by keeping the bundle on its stdin and running it as `mode` says (its
  # `SEAT_MODE`, in the environment the ssh port inherits).
  defp seat!(dir, root, load, mode \\ nil) do
    mirror = Path.join(dir, "mirror.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(root, ["remote", "add", "server", mirror])
    git!(root, ["push", "-q", "server", "main"])

    loadavg = Path.join(dir, "loadavg")
    File.write!(loadavg, "#{load} #{load} #{load} 1/1 1\n")

    report = Path.join(dir, "report.json")

    File.write!(
      report,
      JSON.encode!(%{
        "seat" => "check-178",
        "cpus" => 32,
        "load" => 14,
        "ceiling" => 48,
        "heavy_seats" => 1,
        "held" => [],
        "queued" => [],
        "durations" => %{
          "mix precommit" => %{"seconds" => 300, "samples" => 3, "source" => "history"},
          "prepush" => %{"seconds" => 600, "samples" => 3, "source" => "history"}
        }
      }) <> "\n"
    )

    # Here a precommit takes 600 s and a transport 4 s: the seat finishes first.
    state = Path.join(dir, "state")
    File.mkdir_p!(Path.join(state, "gatehouse"))

    File.write!(
      Path.join(state, "gatehouse/seat-history.tsv"),
      String.duplicate("mix precommit\t600\t0\t\t1\n", 3) <>
        String.duplicate("prepush\t1500\t0\t\t1\n", 3) <>
        String.duplicate("transport\t4\t0\t\t1\n", 3)
    )

    seats = Path.join(dir, "heavy-seats.exs")
    File.write!(seats, ~s|[product: ["check-178": [host: "gate@check"]]]\n|)

    script!(dir, "bin/ssh", """
    #!/bin/sh
    printf '%s\\n' "$*" >> "#{dir}/ssh.log"
    case "$*" in
      *" heavy seat "*) cat "#{report}"; exit 0 ;;
    esac
    n=$(ls "#{dir}" | grep -c '^sent-.*\\.bundle$')
    bundle="#{dir}/sent-$((n + 1)).bundle"
    cat > "$bundle"
    [ "$SEAT_MODE" != refuse ] || { echo "all 8 lane-gate seats of product are busy"; exit 75; }
    commit=$(git -C "#{root}" bundle list-heads "$bundle" | cut -d' ' -f1)
    tree=$(git -C "#{root}" rev-parse "$commit^{tree}")
    echo "lane-gate: seat 1 of product runs tree $tree"
    case "$SEAT_MODE" in
      compile)
        echo "== Compilation error in file lib/app.ex =="
        echo "** (SyntaxError) invalid syntax found on lib/app.ex:2:1"
        echo "precommit: 1 failed, 0 skipped: compile"
        exit 1 ;;
      *)
        echo '{"name":"format","status":"passed","findings":[]}'
        echo "precommit: passed"
        exit 0 ;;
    esac
    """)

    Gatehouse.Config.put_scoped(:env, %{
      "GATEHOUSE_HEAVY_SEATS" => seats,
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "SEAT_MODE" => mode,
      "GATEHOUSE_LOADAVG" => loadavg,
      "GATEHOUSE_SEAT_CPUS" => "16",
      "GATEHOUSE_LOAD_PER_CPU" => "1.5",
      "XDG_STATE_HOME" => state,
      "PATH" => Path.join(dir, "bin") <> ":" <> System.get_env("PATH")
    })
  end

  defp opts(dir, load) do
    mix = script!(dir, "bin/mix", @mix)
    log = Path.join(dir, "bin/mix.log")

    [
      command: [mix, "gatehouse.run"],
      remote_command: [mix, "gatehouse.remote"],
      deps_command: [mix, "deps.compile"],
      ready: [
        cmd: fn argv, at, _env ->
          File.write!(log, "#{at} #{Enum.join(argv, " ")}\n", [:append])
          {"", 0}
        end
      ],
      route: true,
      route_floor: 1.5,
      load_reader: fn -> %{load: load, cores: 16, steal: 0.0} end,
      env: []
    ]
  end

  defp read(dir, name) do
    case File.read(Path.join(dir, name)) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  defp bundles(dir), do: dir |> Path.join("sent-*.bundle") |> Path.wildcard()

  @tag scenario: "coding-loop/FR-764/S1"
  test "an overloaded loop host sends the whole gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    File.write!(Path.join(root, "lib/new.ex"), "defmodule New do\nend\n")
    seat!(dir, root, 88)
    tree = Worktree.snapshot_tree(root)

    check = Gate.check(root, "precommit", "main", opts(dir, 88.0))

    assert read(dir, "bin/mix.log") == ""
    assert [bundle] = bundles(dir)
    {heads, 0} = System.cmd("git", ["bundle", "list-heads", bundle], cd: root)
    [commit | _] = String.split(heads)
    assert Lagrange.Loop.Git.run!(root, ["rev-parse", commit <> "^{tree}"]) == tree
    assert %{passed: true, seat: "check-178", tree: ^tree} = check
    [first | _] = check.log |> File.read!() |> String.split("\n")
    assert first =~ ~r/^route mix precommit: .*-> check-178/, first
    assert first =~ "compile on check-178 (local load 5.5 per core over the floor 1.5)", first
    # The branch, the index and the stash stack are as they were.
    status = Lagrange.Loop.Git.run!(root, ["status", "--porcelain"])
    assert status =~ "?? lib/new.ex"
    refute status =~ ~r/^[MADR]/m
    assert {:error, _} = git(root, ["rev-parse", "--verify", "-q", "refs/stash"])
  end

  @tag scenario: "coding-loop/FR-523/S3"
  @tag subject: "coding-loop/FR-523/S3/the-gate-route"
  test "a load under the floor on all cores and over it on those left sends the gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seat!(dir, root, 8)
    stolen = fn -> %{load: 16.0, cores: 16, steal: 0.5} end

    check =
      Gate.check(root, "precommit", "main", Keyword.put(opts(dir, 16.0), :load_reader, stolen))

    assert File.read!(check.log) =~ "(local load 2 per core over the floor 1.5)"
    assert [_] = bundles(dir)
  end

  @tag scenario: "coding-loop/FR-764/S2"
  test "a light loop host routes as before", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seat!(dir, root, 8)

    check = Gate.check(root, "precommit", "main", opts(dir, 8.0))

    assert read(dir, "bin/mix.log") =~ "gatehouse.remote precommit --seat check-178"
    assert bundles(dir) == []
    assert %{seat: "check-178"} = check
    refute File.read!(check.log) =~ "compile on"
  end

  @tag scenario: "coding-loop/FR-764/S2"
  test "a route floor of 0 keeps today's route", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seat!(dir, root, 88)

    opts = Keyword.put(opts(dir, 88.0), :route_floor, 0)
    assert %{seat: "check-178"} = Gate.check(root, "precommit", "main", opts)

    assert read(dir, "bin/mix.log") =~ "gatehouse.remote precommit --seat check-178"
    assert bundles(dir) == []
  end

  @tag scenario: "coding-loop/FR-764/S3"
  test "a compile error on the seat is a red, not a refusal", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    File.write!(Path.join(root, "lib/app.ex"), "defmodule App do\n")
    seat!(dir, root, 88, "compile")

    check = Gate.check(root, "precommit", "main", opts(dir, 88.0))

    assert read(dir, "bin/mix.log") == ""
    assert %{passed: false, failing: ["compile"], seat: "check-178"} = check
    log = File.read!(check.log)
    assert log =~ "== Compilation error in file lib/app.ex =="
    refute log =~ "refused the run"
  end

  # The loop host's `mix`: a link to the shim, which would send the remote
  # client itself to a seat that has no seat of its own.
  defp shim!(dir) do
    log = Path.join(dir, "shim.log")

    stub =
      script!(dir, "lib/lagrange-mix", """
      #!/bin/sh
      echo "$(pwd) $*" >> "#{log}"
      echo "lane-gate: seat 3 of product runs tree abc"
      echo "gatehouse.remote: no remote seat check-178"
      exit 2
      """)

    link = Path.join(dir, "shim/mix")
    File.mkdir_p!(Path.dirname(link))
    File.ln_s!(stub, link)
    link
  end

  @tag scenario: "coding-loop/FR-764/S4"
  test "a gate run on a shim host never starts a nested mix gatehouse.remote", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seat!(dir, root, 8)
    tree = Worktree.snapshot_tree(root)
    shim = shim!(dir)

    opts = Keyword.put(opts(dir, 8.0), :remote_command, [shim, "gatehouse.remote"])
    check = Gate.check(root, "prepush", "main", opts)

    assert read(dir, "shim.log") == ""
    assert read(dir, "bin/mix.log") == ""
    assert [bundle] = bundles(dir)
    {heads, 0} = System.cmd("git", ["bundle", "list-heads", bundle], cd: root)
    [commit | _] = String.split(heads)
    assert Lagrange.Loop.Git.run!(root, ["rev-parse", commit <> "^{tree}"]) == tree
    assert %{passed: true, seat: "check-178", tree: ^tree} = check
    [first | _] = check.log |> File.read!() |> String.split("\n")
    assert first =~ "compile on check-178 (this host's mix is lagrange-mix)", first
  end

  @tag scenario: "coding-loop/FR-764/S4"
  test "a refused gate on a shim host goes to the shim at once", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seat!(dir, root, 100, "refuse")
    test = self()

    opts =
      Keyword.merge(opts(dir, 100.0),
        remote_command: [shim!(dir), "gatehouse.remote"],
        route_wait: 120,
        route_sleep: fn ms -> send(test, {:slept, ms}) end
      )

    check = Gate.check(root, "precommit", "main", opts)

    refute_received {:slept, _}
    assert length(bundles(dir)) == 1
    assert read(dir, "bin/mix.log") =~ "gatehouse.run precommit"
    assert %{passed: true, route: %{"place" => "local"}} = check
    log = File.read!(check.log)
    assert log =~ "route: check-178 refused the run (exit 75); running here", log
    refute log =~ "waiting up to", log
  end

  @tag scenario: "coding-loop/FR-764/S5"
  test "a seat output with no remote seat runs the gate here", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    seat!(dir, root, 8)
    tree = Worktree.snapshot_tree(root)

    remote =
      script!(dir, "nested/remote", """
      #!/bin/sh
      echo "lane-gate: seat 3 of product runs tree #{tree}"
      echo "gatehouse.remote: no remote seat check-178"
      exit 2
      """)

    opts = Keyword.put(opts(dir, 8.0), :remote_command, [remote, "gatehouse.remote"])
    check = Gate.check(root, "prepush", "main", opts)

    reason = "harness: gatehouse.remote found no remote seat check-178"
    assert read(dir, "bin/mix.log") =~ "gatehouse.run prepush --base main --json"
    assert %{passed: true, exit: 0, tree: ^tree} = check
    refute Map.get(check, :seat)
    assert check.route == %{"place" => "local", "seat" => nil, "reason" => reason}
    assert File.read!(check.log) =~ "route: #{reason}; running here"
  end
end
