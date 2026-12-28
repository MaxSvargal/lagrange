# protects: coding-loop/FR-12300 nothing but its holder takes a slot's tree away, and a git that fails is no answer; coding-loop/FR-12301 a run whose tree is gone goes on in a new one
defmodule Lagrange.Loop.LostSlotTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Crashes, HostProfile, Rehearsal, Slot, Worktree}

  setup %{dir: dir} do
    change = planned("status: approved\n", %{tasks: tasks(["1.1 First", "1.2 Second"])})
    root = repo!(dir, %{"c" => change})
    pool = %{dir: Path.join(dir, "slots"), size: 2, warm: nil}
    {:ok, root: root, pool: pool, slot: Slot.path(pool, 1)}
  end

  @steps [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}]

  defp lose_once(fun) do
    lost = :counters.new(1, [])

    fn ->
      if :counters.get(lost, 1) == 0, do: fun.()
      :counters.add(lost, 1, 1)
      []
    end
  end

  defp goes_on(root, pool, lose) do
    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], @steps, slots: pool, stale: lose_once(lose))

    assert [_, second] = ScriptedAgent.requests(script)
    assert [%{data: data}] = events(loop, "worktree_replaced")
    assert data["worktree"] == second.cwd
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    assert git!(root, ["show", "#{branch}:lib/a.ex"]) == "a"
    assert git!(root, ["show", "#{branch}:lib/b.ex"]) == "b"
    assert Slot.held(pool.dir) == []
    data
  end

  @tag scenario: "coding-loop/FR-12301/S1"
  test "coding-loop/FR-12301/S1 a run whose slot was removed between two tasks ends converged",
       %{root: root, pool: pool, slot: slot} do
    assert goes_on(root, pool, fn -> File.rm_rf!(slot) end)["lost"] == slot
  end

  @tag scenario: "coding-loop/FR-12301/S1"
  test "a run whose slot lost its git directory goes on, the old files kept aside",
       %{root: root, pool: pool, slot: slot} do
    goes_on(root, pool, fn -> File.rm_rf!(Path.join(root, ".git/worktrees/1")) end)
    assert [aside] = Path.wildcard(slot <> ".broken-*")
    assert File.exists?(Path.join(aside, "lib/a.ex"))
  end

  @tag scenario: "coding-loop/FR-12301/S2"
  test "coding-loop/FR-12301/S2 a crash in a tree that is gone is the platform's", %{dir: dir} do
    gone = Path.join(dir, "gone")

    for cwd <- [gone, "/proc"] do
      error = catch_error(Lagrange.Loop.Git.run!(cwd, ["rev-parse", "HEAD"]))
      assert Crashes.class(:error, error, []) == "platform"
    end
  end

  @tag scenario: "coding-loop/FR-12300/S1"
  test "coding-loop/FR-12300/S1 a git that fails for a moment removes no slot",
       %{dir: dir, root: root, pool: pool, slot: slot} do
    {:ok, ^slot} = take(root, pool, "loop/x/1")
    Slot.return(slot, "main")
    write!(slot, "_build/dev/kept", "warm")

    git = Path.join(dir, "git")

    File.write!(git, """
    #!/bin/sh
    if [ "$2" = "#{slot}" ]; then
      case "$*" in *--git-common-dir*) echo "fatal: Resource temporarily unavailable"; exit 128;; esac
    fi
    exec #{System.find_executable("git")} "$@"
    """)

    File.chmod!(git, 0o755)
    Gatehouse.Config.put_scoped(:git, git)

    second = Slot.path(pool, 2)
    assert {:ok, ^second} = take(root, pool, "loop/x/2")
    assert File.read!(Path.join(slot, "_build/dev/kept")) == "warm"
    assert Slot.owner(slot) == "broken"
  end

  defp take(root, pool, branch),
    do:
      Worktree.create(root, "unused", branch, "main",
        slots: pool,
        owner: Ecto.UUID.generate(),
        prepare: false
      )

  @tag scenario: "coding-loop/FR-12300/S2"
  test "coding-loop/FR-12300/S2 a rehearsal takes no slot of its caller's pool", %{dir: dir} do
    root = Path.join(dir, "checkout")
    write!(root, "packages/lagrange_loop/lib/a.ex", "defmodule A, do: nil\n")
    write!(root, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])

    file = Path.join(dir, "host.exs")
    File.write!(file, inspect(root: Path.join(dir, "loops"), slots: 1))
    profile = HostProfile.load!(root, %{"LAGRANGE_LOOP_HOST" => file, "HOME" => dir})
    slot = Slot.path(HostProfile.pool(profile), 1)

    cli = Path.join(dir, "fake-claude")
    File.write!(cli, "#!/bin/sh\necho '2.1.0 (Claude Code)'\n")
    File.chmod!(cli, 0o755)
    script = ScriptedAgent.start([%{write: %{"lib/a.ex" => "defmodule A do end\n"}}])

    assert {:ok, :converged, _path} =
             Rehearsal.run(root, "c",
               model: "haiku",
               scratch: Path.join(dir, "scratch"),
               profile: profile,
               agent: ScriptedAgent,
               agent_opts: [script: script, executable: cli]
             )

    refute File.exists?(slot)
  end
end
