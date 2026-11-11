defmodule Lagrange.Loop.TopologyTest do
  # protects: testing/FR-1189 the watch, its loops, the landing and the green proof keep the topology's invariants under injected faults
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.{Git, Watch, Worktree}
  alias Lagrange.Loop.Store.{Event, Loop}

  @one %{"c" => planned("status: approved\n", %{spec: nil})}
  @two %{
    "a" => planned("status: approved\n", %{spec: nil}),
    "b" => planned("status: approved\n", %{spec: nil})
  }

  # A loop clone (the fixture checkout, detached) and a person's clone of a
  # bare mirror whose `main` and `green` start at the fixture; an observer
  # repository that fetches all three to check the invariants; a
  # `systemd-run` that marks its unit active and a `systemctl` that answers
  # from the unit's state file.
  defp world(dir, changes, opts \\ []) do
    root = repo!(dir, changes, config: "[push: true]")
    mirror = Path.join(dir, "mirror.git")
    observer = Path.join(dir, "observer.git")
    person = Path.join(dir, "person")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(dir, ["init", "-q", "--bare", observer])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "origin", "main", "main:green"])
    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["switch", "-q", "--detach"])
    git!(dir, ["clone", "-q", mirror, person])

    for {key, value} <- [
          {"user.email", "person@example.com"},
          {"user.name", "Person"},
          {"commit.gpgsign", "false"}
        ],
        do: git!(person, ["config", key, value])

    %{
      root: root,
      mirror: mirror,
      observer: observer,
      person: person,
      bin: fakes(dir),
      sup: start_supervised!(Task.Supervisor),
      tick: 0,
      watch: nil,
      runs: [],
      blocked: %{},
      block: Keyword.get(opts, :block, []),
      gate: Keyword.get(opts, :gate, :answers),
      unit: Keyword.get(opts, :unit, &run_unit/2)
    }
  end

  defp fakes(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))

    script!(bin, "systemd-run", """
    printf '%s\\n' "$*" >> #{bin}/systemd-run.calls
    while [ "$1" != "--" ]; do
      [ "$1" = --unit ] && echo active > #{bin}/units/$2
      shift
    done
    """)

    script!(bin, "systemctl", """
    case "$*" in
      *Version*) echo 255 ;;
      *ActiveState*) for u; do :; done; cat #{bin}/units/$u 2>/dev/null || echo inactive ;;
    esac
    """)

    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp worktrees(w), do: Path.join(Path.dirname(w.root), "worktrees")

  # One watch tick in a watch process of its own, the loops its units
  # started run until they finish or block, then the invariants, then the
  # night's green proof.
  defp step(w) do
    w = stop_watch(%{w | tick: w.tick + 1})
    test = self()

    {:ok, pid} =
      Task.Supervisor.start_child(w.sup, fn ->
        decision =
          Watch.tick(w.root,
            base: "main",
            worktrees: worktrees(w),
            path: w.bin <> ":" <> System.get_env("PATH", "")
          )

        send(test, {:ticked, self(), decision})
        receive do: (:stop -> :ok)
      end)

    ref = Process.monitor(pid)

    decision =
      receive do
        {:ticked, ^pid, decision} -> decision
        {:DOWN, ^ref, _, _, reason} -> flunk("tick #{w.tick} crashed: #{inspect(reason)}")
      after
        60_000 -> flunk("tick #{w.tick} did not end")
      end

    new = units(w) -- w.runs
    w = Enum.reduce(new, %{w | watch: {pid, ref}, runs: w.runs ++ new}, &launch(&2, &1))
    invariants!(w, decision)
    night(w)
    w
  end

  defp stop_watch(%{watch: nil} = w), do: w

  defp stop_watch(%{watch: {pid, ref}} = w) do
    send(pid, :stop)
    receive do: ({:DOWN, ^ref, _, _, _} -> %{w | watch: nil})
  end

  defp kill_watch(%{watch: {pid, ref}} = w) do
    Process.exit(pid, :kill)
    receive do: ({:DOWN, ^ref, _, _, :killed} -> %{w | watch: nil})
  end

  defp units(w) do
    file = Path.join(w.bin, "systemd-run.calls")

    if File.exists?(file) do
      for line <- String.split(File.read!(file), "\n", trim: true),
          [_, run] <- [Regex.run(~r/--loop (\S+)/, line)],
          do: run
    else
      []
    end
  end

  defp launch(w, run) do
    test = self()
    unit = Path.join([w.bin, "units", "lagrange-loop-" <> run])
    fun = w.unit
    opts = runner_opts(w, run)

    {:ok, _} =
      Task.Supervisor.start_child(w.sup, fn ->
        result = fun.(w, {run, opts})
        File.write!(unit, "inactive\n")
        send(test, {:finished, run, result})
      end)

    settle(w, run)
  end

  defp run_unit(w, {run, opts}), do: Watch.run_started(w.root, run, opts)

  defp runner_opts(w, run) do
    test = self()
    [loop] = loops(w.root, run)

    steps =
      for c <- loop.changes do
        %{
          write: %{"lib/#{c}.ex" => "defmodule #{String.upcase(c)} do\nend\n"},
          run: turn(test, w.mirror, run, c, c in w.block)
        }
      end

    [
      agent: ScriptedAgent,
      agent_opts: [script: ScriptedAgent.start(steps)],
      review: [
        agent_opts: [
          script: ScriptedAgent.start(Enum.map(loop.changes, fn _ -> verdict("pass") end))
        ]
      ],
      check: gate(test, run, w.gate),
      prepare: false,
      preflight: [validate: fn _root, _change -> :ok end],
      env: %{},
      land: true,
      worktrees: worktrees(w)
    ]
  end

  defp turn(test, mirror, run, change, block?) do
    fn request ->
      head = git!(request.cwd, ["rev-parse", "HEAD"])
      send(test, {:turn, run, change, head, git!(mirror, ["rev-parse", "green"])})

      if block? do
        send(test, {:blocked, run, self()})
        receive do: (:go -> :ok)
      end
    end
  end

  defp gate(test, run, :hangs) do
    fn _dir, _gate, _base, _opts ->
      send(test, {:blocked, run, self()})
      receive do: (:never -> nil)
    end
  end

  defp gate(test, run, :answers) do
    fn dir, gate, _base, _opts ->
      check = check(dir)
      send(test, {:check, run, gate, check.tree})
      check
    end
  end

  defp settle(w, run) do
    receive do
      {:finished, ^run, _} -> w
      {:blocked, ^run, pid} -> %{w | blocked: Map.put(w.blocked, run, pid)}
    after
      120_000 -> flunk("loop #{run} neither finished nor blocked after tick #{w.tick}")
    end
  end

  defp release(w, run) do
    send(Map.fetch!(w.blocked, run), :go)
    settle(%{w | blocked: Map.delete(w.blocked, run)}, run)
  end

  # The night proves the mirror's main whole and moves green onto it; a
  # main holding NIGHT-FAIL fails the whole proof.
  defp night(w) do
    main = git!(w.mirror, ["rev-parse", "main"])
    green = git!(w.mirror, ["rev-parse", "green"])
    red? = match?({:ok, _}, Git.run(w.mirror, ["grep", "-q", "NIGHT-FAIL", main]))

    if main != green and not red?,
      do: git!(w.mirror, ["update-ref", "refs/heads/green", main, green])
  end

  defp invariants!(w, decision) do
    o = w.observer
    git!(o, ["fetch", "-q", "--no-tags", "--prune", w.mirror, "+refs/heads/*:refs/mirror/*"])

    for {name, clone} <- [{"loop", w.root}, {"person", w.person}] do
      git!(o, [
        "fetch",
        "-q",
        "--no-tags",
        "--prune",
        clone,
        "+refs/heads/*:refs/clone/#{name}/*",
        "+HEAD:refs/clone/#{name}-head"
      ])
    end

    main = Git.commit(o, "refs/mirror/main")
    green = Git.commit(o, "refs/mirror/green")

    holds!(
      w,
      ancestor?(o, green, main),
      "the mirror's green is main or an ancestor of it",
      green,
      main
    )

    live = Watch.live(w.root)

    for %{loop: loop} <- live,
        change <- loop.changes,
        branch =
          Git.commit(
            o,
            "refs/clone/loop/" <> Worktree.branch(change, String.slice(loop.id, 0, 8))
          ),
        branch != nil do
      cut = git!(o, ["merge-base", branch, main])

      holds!(
        w,
        ancestor?(o, cut, green),
        "every live loop's branch was cut from green or an ancestor of it",
        cut,
        green
      )
    end

    for name <- ["loop", "person"],
        ref <- ["refs/clone/#{name}/main", "refs/clone/#{name}-head"],
        sha = Git.commit(o, ref),
        sha != nil do
      holds!(w, ancestor?(o, sha, main), "no clone holds a local commit on main", sha, main)
    end

    running = for %{loop: l} <- live, c <- l.changes, into: MapSet.new(), do: c
    done = for l <- loops(w.root), l.outcome != nil, c <- l.changes, into: MapSet.new(), do: c

    for r <- decision.rows,
        r.status == "approved",
        not MapSet.member?(running, r.id),
        not MapSet.member?(done, r.id) do
      holds!(
        w,
        not List.keymember?(decision.waiting, r.id, 0),
        "every approved change with no live loop has a finished loop or is startable",
        r.id,
        inspect(List.keyfind(decision.waiting, r.id, 0))
      )
    end
  end

  defp holds!(_w, true, _name, _a, _b), do: :ok

  defp holds!(w, false, name, a, b),
    do: flunk("invariant broken after tick #{w.tick}: #{name} (#{a} #{b})")

  defp ancestor?(dir, a, b),
    do: match?({:ok, _}, Git.run(dir, ["merge-base", "--is-ancestor", a, b]))

  defp loops(root, prefix \\ nil) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: prefix})
    |> Ash.read!()
  end

  defp orphaned(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "orphaned")
    |> Ash.read!()
  end

  defp steps(w, n), do: Enum.reduce(1..n, w, fn _, w -> step(w) end)

  # The person pushes a commit of `path` to the mirror's main.
  defp push!(w, path, body) do
    git!(w.person, ["fetch", "-q", "origin"])
    git!(w.person, ["checkout", "-q", "-B", "main", "origin/main"])
    write!(w.person, path, body)
    git!(w.person, ["add", "-A"])
    git!(w.person, ["commit", "-q", "-m", "person #{path}"])
    git!(w.person, ["push", "-q", "origin", "main"])
    git!(w.mirror, ["rev-parse", "main"])
  end

  # A deploy: the loop clone fetches and detaches at the mirror's main.
  defp deploy!(w) do
    git!(w.root, ["fetch", "-q", "origin"])
    git!(w.root, ["checkout", "-q", "--detach", "origin/main"])
  end

  defp landed!(w, files) do
    assert orphaned(w.root) == []
    assert [_ | _] = loops = loops(w.root)

    assert Enum.all?(loops, &(&1.outcome == :converged))
    main = git!(w.mirror, ["rev-parse", "main"])
    assert git!(w.mirror, ["rev-parse", "green"]) == main
    for f <- files, do: assert(git!(w.mirror, ["cat-file", "-t", "#{main}:#{f}"]) == "blob")
  end

  defp turns do
    receive do
      {:turn, _, _, _, _} = turn -> [turn | turns()]
    after
      0 -> []
    end
  end

  defp checks do
    receive do
      {:check, run, _, tree} -> [{run, tree} | checks()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1189/S1"
  test "the watch killed during a coder turn leaves the loop in its unit to land", %{dir: dir} do
    w = step(world(dir, @one, block: ["c"]))
    [run] = Map.keys(w.blocked)
    w = w |> kill_watch() |> steps(2) |> release(run) |> steps(3)
    landed!(w, ["lib/c.ex"])
  end

  @tag scenario: "testing/FR-1189/S1"
  test "a red base: the change starts from green and lands", %{dir: dir} do
    w = world(dir, @one)
    push!(w, "lib/broken.ex", "NIGHT-FAIL\n")
    w |> steps(5) |> landed!(["lib/c.ex", "lib/broken.ex"])
  end

  @tag scenario: "testing/FR-1189/S1"
  test "a loop clone whose local main diverged from the mirror", %{dir: dir} do
    w = world(dir, @one, block: ["c"])
    tree = git!(w.root, ["rev-parse", "main^{tree}"])
    local = git!(w.root, ["commit-tree", tree, "-p", "main", "-m", "a local commit"])
    git!(w.root, ["update-ref", "refs/heads/main", local])
    w = step(w)
    [run] = Map.keys(w.blocked)
    w = w |> steps(2) |> release(run) |> steps(2)
    landed!(w, ["lib/c.ex"])
    assert {:error, _} = Git.run(w.mirror, ["cat-file", "-e", local])
  end

  @tag scenario: "testing/FR-1189/S1"
  test "a gate that never answers keeps its loop live without orphaning it", %{dir: dir} do
    w = steps(world(dir, @one, gate: :hangs), 5)
    assert [%{loop: %{changes: ["c"]}}] = Watch.live(w.root)
    assert orphaned(w.root) == []
  end

  @tag scenario: "testing/FR-1189/S1"
  test "a deploy during a coder turn: the clone moves and the watch restarts", %{dir: dir} do
    w = step(world(dir, @one, block: ["c"]))
    [run] = Map.keys(w.blocked)
    push!(w, "lib/person.ex", "defmodule Person do\nend\n")
    deploy!(w)
    w = w |> kill_watch() |> steps(2) |> release(run) |> steps(2)
    landed!(w, ["lib/c.ex", "lib/person.ex"])
  end

  @tag scenario: "testing/FR-1189/S1"
  test "an origin fetched before the mirror moved", %{dir: dir} do
    w = step(world(dir, @one, block: ["c"]))
    [run] = Map.keys(w.blocked)
    push!(w, "lib/person.ex", "defmodule Person do\nend\n")
    w = w |> steps(2) |> release(run) |> steps(2)
    landed!(w, ["lib/c.ex", "lib/person.ex"])
  end

  # A landing that rewrites the mirror's main and leaves green behind.
  defp stub_landing(w, _unit) do
    git!(w.person, ["commit", "-q", "--amend", "-m", "Land c"])
    git!(w.person, ["push", "-q", "--force", "origin", "HEAD:main"])
  end

  @tag scenario: "testing/FR-1189/S2"
  test "a stub landing that pushes main without green fails the tick naming both shas",
       %{dir: dir} do
    w = world(dir, @one, unit: &stub_landing/2)
    green = git!(w.mirror, ["rev-parse", "green"])
    error = assert_raise ExUnit.AssertionError, fn -> step(w) end
    main = git!(w.mirror, ["rev-parse", "main"])
    refute main == green
    assert error.message =~ "after tick 1: the mirror's green is main or an ancestor of it"
    assert error.message =~ "(#{green} #{main})"
  end

  @tag scenario: "testing/FR-1189/S3"
  test "a red base and a stale origin: each change starts from green and lands proved",
       %{dir: dir} do
    w = world(dir, @two)
    green = git!(w.mirror, ["rev-parse", "green"])
    red = push!(w, "lib/broken.ex", "NIGHT-FAIL\n")
    refute git!(w.root, ["rev-parse", "refs/remotes/origin/main"]) == red

    w = steps(w, 3)

    turns = turns()
    assert Enum.sort(for {:turn, _, c, _, _} <- turns, do: c) == ["a", "b"]
    for {:turn, _, _, head, at} <- turns, do: assert(head == at)
    assert {:turn, _, _, ^green, _} = hd(turns)
    refute Enum.any?(loops(w.root), &(&1.outcome == :refused))

    checked = checks()

    landed =
      for l <- loops(w.root), e <- events(l, "landed") do
        assert {String.slice(l.id, 0, 8), e.data["tree"]} in checked
        assert e.data["pushed"] == true
        e.data["merge"]
      end

    assert length(landed) == 2
    main = git!(w.mirror, ["rev-parse", "main"])
    assert main in landed
    assert git!(w.mirror, ["rev-parse", "green"]) == main
    landed!(w, ["lib/a.ex", "lib/b.ex", "lib/broken.ex"])
  end
end
