# protects: coding-loop/FR-447 a loop takes a warm slot at a fixed path, cleaned of the last loop's files but its deps and build, waiting while the pool is full, and a slot seeded from the seed holds links that resolve inside it
defmodule Lagrange.Loop.SlotTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Slot, Warm, Worktree}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  @lock ~s(%{\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)
  @test_env [{"MIX_ENV", "test"}]

  setup %{dir: dir} do
    root = repo!(dir, %{}, files: %{"mix.lock" => @lock, ".gitignore" => "/deps/\n/_build/\n"})
    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: Path.join(dir, "warm")}
    {:ok, root: root, pool: pool}
  end

  # A mix stand-in: `deps.get` writes `deps/dep_a` and the git dependency
  # `deps/kit` with its in-tree package `kit_core`; `compile` builds each
  # dependency app of `MIX_ENV` (Mix's default `dev`) once, telling the
  # test, `dep_a` with Mix's relative `priv` link and an absolute one.
  defp stub(test \\ self()) do
    fn ["mix" | args], dir, env ->
      send(test, {:mix, args})
      mix_env = with {_, value} <- List.keyfind(env, "MIX_ENV", 0), do: value

      case args do
        ["deps.get"] ->
          unless File.exists?(Path.join(dir, "deps/dep_a")) do
            write!(dir, "deps/dep_a/lib/a.ex", "defmodule A do\nend\n")
            write!(dir, "deps/dep_a/priv/data.txt", "data")
            write!(dir, "deps/kit/mix.exs", "defmodule Kit.MixProject do\nend\n")
            write!(dir, "deps/kit/packages/kit_core/mix.exs", "defmodule KitCore do\nend\n")
          end

        ["compile"] ->
          libs = Path.join(dir, "_build/#{mix_env || "dev"}/lib")
          lib = Path.join(libs, "dep_a")

          unless File.exists?(Path.join(lib, "ebin/a.beam")) do
            send(test, {:compiled_dep, "dep_a", mix_env})
            write!(lib, "ebin/a.beam", "beam")
            File.ln_s!("../../../../deps/dep_a/priv", Path.join(lib, "priv"))
            File.ln_s!(Path.join(dir, "deps/dep_a/lib"), Path.join(lib, "src"))
          end

          for app <- ["kit", "kit_core"],
              not File.exists?(Path.join([libs, app, "ebin", app <> ".app"])) do
            send(test, {:compiled_dep, app, mix_env})
            write!(libs, "#{app}/ebin/#{app}.app", "app")
          end

          write!(libs, "app/ebin/app.beam", "app")

        _ ->
          :ok
      end

      {"", 0}
    end
  end

  defp flush_compiled do
    receive do
      {:compiled_dep, _, _} -> flush_compiled()
    after
      0 -> :ok
    end
  end

  defp take(root, pool, branch, owner, opts \\ []),
    do:
      Worktree.create(
        root,
        "unused",
        branch,
        "main",
        [slots: pool, owner: owner, cmd: stub()] ++ opts
      )

  defp prepared(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "prepared")
    |> Ash.read!()
    |> Enum.map(& &1.data)
  end

  defp worktrees(root) do
    for "worktree " <> path <- String.split(git!(root, ["worktree", "list", "--porcelain"]), "\n"),
        do: path
  end

  setup do
    {:ok, a: Ecto.UUID.generate(), b: Ecto.UUID.generate()}
  end

  @tag scenario: "coding-loop/FR-447/S1"
  test "a second loop reuses the slot at its path and compiles no dependency again",
       %{root: root, pool: pool, a: a, b: b} do
    assert {:ok, slot} = take(root, pool, "loop/c/1", a)
    assert slot == Slot.path(pool, 1)
    assert_received {:compiled_dep, "dep_a", "test"}
    flush_compiled()
    assert Slot.owner(slot) == a
    assert :ok = Slot.return(slot, "main")
    assert Slot.owner(slot) == nil

    assert {:ok, ^slot} = take(root, pool, "loop/c/2", b)
    refute_received {:compiled_dep, _, _}
    assert git!(slot, ["branch", "--show-current"]) == "loop/c/2"
    assert [%{"source" => "cold"}, %{"source" => "slot"}] = prepared(root)
  end

  @tag scenario: "coding-loop/FR-447/S2"
  test "no file of the last loop crosses into the next, but deps and the build stay",
       %{root: root, pool: pool, a: a, b: b} do
    {:ok, slot} = take(root, pool, "loop/c/1", a)
    write!(slot, "lib/left.ex", "untracked")
    write!(slot, "lib/app.ex", "dirty")
    write!(slot, "tmp/ignored/file", "x")
    Slot.return(slot, "main")
    write!(slot, "lib/after.ex", "left after the return")

    assert {:ok, ^slot} = take(root, pool, "loop/c/2", b)
    assert git!(slot, ["status", "--porcelain", "--ignored=no"]) == ""
    refute File.exists?(Path.join(slot, "lib/left.ex"))
    refute File.exists?(Path.join(slot, "lib/after.ex"))
    refute File.exists?(Path.join(slot, "tmp/ignored/file"))
    assert File.read!(Path.join(slot, "lib/app.ex")) == "defmodule App do\nend\n"
    assert File.read!(Path.join(slot, "deps/dep_a/lib/a.ex")) =~ "defmodule A"
    assert File.exists?(Path.join(slot, "_build/test/lib/dep_a/ebin/a.beam"))
  end

  @tag scenario: "coding-loop/FR-447/S3"
  test "a loop that finds the pool full waits, adds no worktree, and takes the slot once returned",
       %{root: root, pool: pool, a: a, b: b} do
    {:ok, slot} = take(root, pool, "loop/c/1", a)
    before = worktrees(root)
    test = self()

    # Each wait tells the test and holds until the test lets it look again.
    retry = fn _ms ->
      send(test, {:sleeping, self()})

      receive do
        :retry -> :ok
      end
    end

    waiter =
      Task.async(fn ->
        take(root, pool, "loop/c/2", b,
          waiting: fn -> send(test, :queued) end,
          sleep: retry,
          every_ms: 10
        )
      end)

    assert_receive :queued
    assert_receive {:sleeping, sleeper}
    assert worktrees(root) == before
    assert Slot.owner(slot) == a
    Slot.return(slot, "main")
    send(sleeper, :retry)
    assert {:ok, ^slot} = Task.await(waiter)
    assert Slot.owner(slot) == b
    assert worktrees(root) == before
  end

  @tag scenario: "coding-loop/FR-447/S1"
  test "a loop run with a pool works in the slot and gives it back when it ends",
       %{root: root, pool: pool, dir: dir} do
    write!(root, "openspec/changes/c/tasks.md", tasks(["1.1 First"]))
    write!(root, "openspec/changes/c/proposal.md", "# c\n")
    write!(root, "openspec/changes/c/.openspec.yaml", "schema: lagrange\nblast_radius: coupled\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "change c"])

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], slots: pool)

    assert worktree(loop) == Slot.path(pool, 1)
    assert Slot.owner(Slot.path(pool, 1)) == nil
    refute File.exists?(Path.join(dir, "worktrees"))
  end

  test "a slot seeded from the seed holds deps hard-linked and build links inside it",
       %{root: root, pool: pool, dir: dir, a: a} do
    source = Path.join(dir, "source")
    git!(root, ["worktree", "add", "-q", "--detach", source, "main"])
    run = stub()
    for step <- [["deps.get"], ["compile"]], do: run.(["mix" | step], source, @test_env)
    assert_received {:compiled_dep, "dep_a", "test"}
    flush_compiled()
    key = Warm.key_of_dir(source)
    assert :built = Warm.ensure(pool.warm, key, &Warm.fill(&1, source, key))
    File.rm_rf!(source)

    assert {:ok, slot} = take(root, pool, "loop/c/1", a)
    assert [%{"source" => "seed", "hit" => true}] = prepared(root)

    seed = Warm.dir(pool.warm, key)
    {:ok, %{inode: inode}} = File.stat(Path.join(seed, "deps/dep_a/lib/a.ex"))
    assert {:ok, %{inode: ^inode}} = File.stat(Path.join(slot, "deps/dep_a/lib/a.ex"))

    for link <- ["priv", "src"] do
      path = Path.join(slot, "_build/test/lib/dep_a/" <> link)
      assert {:ok, %File.Stat{type: :symlink}} = File.lstat(path)
      {:ok, target} = :file.read_link(path)
      resolved = Path.expand(to_string(target), Path.dirname(path))
      assert String.starts_with?(resolved, slot <> "/"), "#{link} points at #{resolved}"
      assert File.dir?(path)
    end

    refute_received {:compiled_dep, _, _}
  end

  @tag scenario: "coding-loop/FR-1902/S1"
  test "a slot taken on a seeded key compiles no dependency app in test or in dev",
       %{root: root, pool: pool, dir: dir, a: a} do
    source = Path.join(dir, "source")
    git!(root, ["worktree", "add", "-q", "--detach", source, "main"])
    run = stub()
    run.(["mix", "deps.get"], source, @test_env)
    for env <- ["test", "dev"], do: run.(["mix", "compile"], source, [{"MIX_ENV", env}])
    assert_received {:compiled_dep, "kit_core", "dev"}
    flush_compiled()
    key = Warm.key_of_dir(source)
    assert :built = Warm.ensure(pool.warm, key, &Warm.fill(&1, source, key))
    File.rm_rf!(source)

    assert {:ok, slot} = take(root, pool, "loop/c/1", a)
    assert [%{"source" => "seed"}] = prepared(root)

    for env <- ["test", "dev"] do
      run.(["mix", "compile"], slot, [{"MIX_ENV", env}])
      assert File.exists?(Path.join(slot, "_build/#{env}/lib/kit_core/ebin/kit_core.app"))
    end

    refute_received {:compiled_dep, _, _}
    refute File.exists?(Path.join(Warm.dir(pool.warm, key), "_build/dev/lib/app"))
  end

  @tag subject: "Lagrange.Loop.Slot.switch/3"
  test "a slot left by a repository that is gone is added again for the one taking it",
       %{root: root, pool: pool, dir: dir, a: a, b: b} do
    {:ok, slot} = take(root, pool, "loop/c/1", a)
    Slot.return(slot, "main")

    # A rehearsal's scratch product is removed and a new one made at the same path.
    File.rm_rf!(root)
    root = repo!(dir, %{}, files: %{"mix.lock" => @lock, ".gitignore" => "/deps/\n/_build/\n"})

    assert {:ok, ^slot} = take(root, pool, "loop/c/2", b)
    assert slot in worktrees(root)
    assert git!(slot, ["branch", "--show-current"]) == "loop/c/2"

    # A slot that is a worktree of another, living repository is not taken as placed.
    other = repo!(Path.join(dir, "other"), %{}, files: %{".gitignore" => "/deps/\n/_build/\n"})
    Slot.return(slot, "main")
    assert {:ok, ^slot} = take(other, pool, "loop/c/3", a)
    assert slot in worktrees(other)
  end

  defp returned(root, pool, a) do
    write!(root, "packages/kept/lib/kept.ex", "defmodule Kept do\nend\n")
    write!(root, "packages/kept/.gitignore", "/_build/\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "kept package"])
    {:ok, slot} = take(root, pool, "loop/c/1", a)
    Slot.return(slot, "main")
    slot
  end

  @tag subject: "Lagrange.Loop.Slot.switch/3"
  test "the build of a package the branch does not track is removed, the tracked ones stay",
       %{root: root, pool: pool, a: a} do
    slot = returned(root, pool, a)
    write!(slot, "packages/gone/_build/dev/lib/gone/ebin/gone.beam", "beam")
    write!(slot, "packages/gone/deps/dep_g/lib/g.ex", "dep")
    write!(slot, "packages/kept/_build/dev/lib/kept/ebin/kept.beam", "beam")

    assert :ok = Slot.switch(root, slot, {:create, "loop/c/2", "main"})
    refute File.exists?(Path.join(slot, "packages/gone"))
    assert File.exists?(Path.join(slot, "packages/kept/_build/dev/lib/kept/ebin/kept.beam"))
    assert File.exists?(Path.join(slot, "_build/test/lib/dep_a/ebin/a.beam"))
    assert File.exists?(Path.join(slot, "deps/dep_a/lib/a.ex"))
  end

  # 8 of 8 `Skill lagrange-lane-protocol` calls in Lagrange slots in the week
  # to 2026-12-19 failed "Unknown skill": the slot had no .claude/skills.
  # The fixture tracks its own `.claude/skills/lagrange-lane-protocol`.
  @tag scenario: "coding-loop/FR-10459/S1"
  test "a switched slot invokes the platform's skills by name and stays clean",
       %{root: root, pool: pool, a: a} do
    plugin = "packages/gatehouse_openspec/priv/claude_plugin/skills"
    write!(root, plugin <> "/lagrange-reviewer/SKILL.md", "rules\n")
    write!(root, plugin <> "/lagrange-lane-protocol/SKILL.md", "platform's\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "skills"])
    slot = returned(root, pool, a)
    own = Path.join(slot, ".claude/skills/lagrange-lane-protocol/SKILL.md")

    for branch <- ["loop/c/2", "loop/c/3"] do
      assert :ok = Slot.switch(root, slot, {:create, branch, "main"})
      assert Lagrange.Loop.Skills.find(slot, "lagrange-reviewer") == {:ok, "lagrange-reviewer"}
      assert File.read!(own) == "---\nname: lagrange-lane-protocol\n---\n"
      assert git!(slot, ["status", "--porcelain"]) == ""
    end
  end

  @tag subject: "Lagrange.Loop.Slot.switch/3"
  test "an untracked source file the clean keeps still leaves the slot dirty",
       %{root: root, pool: pool, a: a} do
    slot = returned(root, pool, a)
    write!(slot, "lib/deps/real.ex", "defmodule Real do\nend\n")

    assert {:error, {:dirty, status}} = Slot.switch(root, slot, {:create, "loop/c/2", "main"})
    assert status =~ "lib/deps/"
    assert File.exists?(Path.join(slot, "lib/deps/real.ex"))
  end

  @tag subject: "Lagrange.Loop.Slot.switch/3"
  test "an untracked file the new base tracks does not stop the switch",
       %{root: root, pool: pool, a: a} do
    slot = returned(root, pool, a)
    write!(root, "docs/review.md", "landed\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "review"])
    write!(slot, "docs/review.md", "left by a partial checkout\n")

    assert :ok = Slot.switch(root, slot, {:create, "loop/c/2", "main"})
    assert File.read!(Path.join(slot, "docs/review.md")) == "landed\n"
  end

  @tag scenario: "coding-loop/FR-2043/S1"
  @tag skip: if(File.dir?("/proc/self"), do: false, else: "the stop reads /proc")
  test "a process a dead loop left writing in the slot is stopped before the clean",
       %{root: root, pool: pool, a: a} do
    slot = returned(root, pool, a)
    File.mkdir_p!(Path.join(slot, "tmp/writer"))

    {out, 0} =
      System.cmd(
        "sh",
        [
          "-c",
          "(while :; do mkdir -p tmp/writer/$$-$RANDOM; sleep 0.05; done) >/dev/null 2>&1 & echo $!"
        ],
        cd: slot
      )

    writer = String.trim(out)
    on_exit(fn -> System.cmd("kill", ["-s", "KILL", writer], stderr_to_stdout: true) end)
    assert {:ok, _} = File.read_link("/proc/#{writer}/cwd")

    assert :ok = Slot.switch(root, slot, {:create, "loop/c/2", "main"})
    assert {:error, _} = File.read_link("/proc/#{writer}/cwd")
    assert git!(slot, ["status", "--porcelain"]) == ""
    refute File.exists?(Path.join(slot, "tmp"))
  end

  @tag subject: "Lagrange.Loop.Slot.broken/2"
  test "a slot the clean leaves dirty is refused, and a take saves that file first",
       %{root: root, pool: pool, a: a, b: b} do
    slot = returned(root, pool, a)
    write!(slot, "lib/deps/real.ex", "defmodule Real do\nend\n")

    assert {:error, {:dirty, status}} = Slot.switch(root, slot, {:create, "loop/c/2", "main"})
    assert status =~ "lib/deps/"

    assert {:ok, ^slot} = take(root, pool, "loop/c/3", b)
    assert [%{"ref" => ref}] = salvaged(root)
    assert git!(root, ["show", ref <> ":lib/deps/real.ex"]) =~ "defmodule Real"
  end

  defp salvaged(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "salvaged")
    |> Ash.read!()
    |> Enum.map(& &1.data)
  end

  # A dead loop's slot: no owner, its branch checked out, a changed and an untracked file.
  defp abandoned!(root, pool, owner) do
    {:ok, slot} = take(root, pool, "loop/old/1", owner)
    write!(slot, "lib/app.ex", "changed")
    write!(slot, "lib/invariants.ex", "untracked")
    File.rm!(slot <> ".owner")
    slot
  end

  test "a slot an ended loop left dirty is saved under a salvage ref before it is handed out",
       %{root: root, pool: pool, a: a, b: b} do
    slot = abandoned!(root, pool, a)

    assert {:ok, ^slot} = take(root, pool, "loop/c/2", b)
    assert git!(slot, ["status", "--porcelain"]) == ""
    assert git!(slot, ["branch", "--show-current"]) == "loop/c/2"

    assert [%{"ref" => "refs/loop/salvage/1/" <> _ = ref, "branch" => "loop/old/1"} = data] =
             salvaged(root)

    assert data["taker"] == b
    assert git!(root, ["show", ref <> ":lib/invariants.ex"]) == "untracked"
    assert git!(root, ["show", ref <> ":lib/app.ex"]) == "changed"
  end

  test "a slot whose last run was killed inside a git write is handed out, its work saved",
       %{root: root, pool: pool, a: a, b: b} do
    slot = abandoned!(root, pool, a)
    lock = git!(slot, ["rev-parse", "--path-format=absolute", "--git-path", "index.lock"])
    File.write!(lock, "")

    assert {:ok, ^slot} = take(root, pool, "loop/c/2", b)
    refute File.exists?(lock)
    assert [%{"branch" => "loop/old/1"}] = salvaged(root)
  end

  test "a slot whose work cannot be saved is skipped, its files kept, and the run goes on",
       %{dir: dir, root: root, a: a, b: b} do
    pool = %{dir: Path.join(dir, "slots2"), size: 2, warm: nil}
    slot = abandoned!(root, pool, a)
    git!(root, ["update-ref", "refs/loop/salvage/1", git!(root, ["rev-parse", "main"])])

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert {:ok, other} = take(root, pool, "loop/c/2", b)
        assert other == Slot.path(pool, 2)
      end)

    assert log =~ "could not be saved"
    assert Slot.owner(slot) == "broken"
    assert File.read!(Path.join(slot, "lib/invariants.ex")) == "untracked"
    assert File.read!(Path.join(slot, "lib/app.ex")) == "changed"
    assert salvaged(root) == []
  end
end
