# protects: coding-loop/FR-446 the seed of the base serves a slot after a main move, the scratch build follows the base and is lent to a lane, a killed git's index.lock does not stop a seed build, and a slot's writes never damage a seed
defmodule Lagrange.Loop.WarmPoolHitTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Warm

  @lock ~s(%{\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)
  @new ~s(%{\n  "dep_a": {:hex, :dep_a, "1.1.0"},\n}\n)

  defp mix(test) do
    fn
      ["nice", "-n", "19", _mix | args], dir, env ->
        mix(test).(["mix" | args], dir, env)

      ["mix" | args], dir, _env ->
        send(test, {:mix, args, dir})
        if args == ["deps.get"], do: write!(dir, "deps/dep_a/lib/a.ex", "a")
        if args == ["compile"], do: write!(dir, "_build/test/lib/dep_a/ebin/dep_a.app", "app")
        {"", 0}
    end
  end

  defp product!(dir) do
    repo!(dir, %{},
      files: %{
        "mix.lock" => @lock,
        "config/config.exs" => "import Config\nconfig :dep_a, mode: :slow\n",
        ".gitignore" => "deps/\n_build/\n"
      }
    )
  end

  defp pool(dir), do: %{dir: Path.join(dir, "slots"), size: 1, warm: Path.join(dir, "warm")}

  defp refresh(root, pool) do
    head = String.trim(git!(root, ["rev-parse", "HEAD"]))
    Warm.refresh(root, head, pool, start: & &1.(), cmd: mix(self()))
  end

  defp scratch(root, pool), do: Path.join([pool.warm, ".scratch", Path.basename(root)])

  defp flush do
    receive do
      _ -> flush()
    after
      0 -> :ok
    end
  end

  @tag scenario: "coding-loop/FR-446/S1"
  @tag subject: "coding-loop/FR-446/S1/a-config-only-move"
  test "a main move that changes only config keeps the seed, which seeds a slot of the new main",
       %{dir: dir} do
    root = product!(dir)
    pool = pool(dir)
    scratch = scratch(root, pool)
    assert refresh(root, pool) == :started
    key = Warm.key_of_commit(root, "main")
    assert {:ok, _} = Warm.seed(pool.warm, key)
    flush()

    write!(root, "config/config.exs", "import Config\nconfig :dep_a, mode: :fast\n")
    git!(root, ["commit", "-q", "-am", "move config"])

    assert Warm.key_of_commit(root, "main") == key
    assert refresh(root, pool) == :present
    assert git!(scratch, ["rev-parse", "HEAD"]) == git!(root, ["rev-parse", "main"])
    assert_received {:mix, ["compile"], ^scratch}

    slot = Path.join(dir, "slot")
    git!(root, ["worktree", "add", "-q", "--detach", slot, "main"])
    assert Warm.seed_slot(pool.warm, Warm.key_of_dir(slot), slot) == :hit
    assert File.read!(Path.join(slot, "deps/dep_a/lib/a.ex")) == "a"
  end

  @tag scenario: "coding-loop/FR-446/S1"
  @tag subject: "coding-loop/FR-446/S1/a-killed-gits-lock"
  test "a killed git's index.lock in the scratch does not stop the next seed", %{dir: dir} do
    root = product!(dir)
    pool = pool(dir)
    assert refresh(root, pool) == :started

    lock =
      String.trim(
        git!(scratch(root, pool), [
          "rev-parse",
          "--path-format=absolute",
          "--git-path",
          "index.lock"
        ])
      )

    File.write!(lock, "")
    write!(root, "mix.lock", @new)
    git!(root, ["commit", "-q", "-am", "bump dep_a"])

    assert refresh(root, pool) == :started
    assert {:ok, _} = Warm.seed(pool.warm, Warm.key_of_commit(root, "main"))
    refute File.exists?(lock)
  end

  test "a lane is lent the scratch build only while no build holds it", %{dir: dir} do
    root = product!(dir)
    pool = pool(dir)
    scratch = scratch(root, pool)
    assert Warm.lend(pool.warm, root, &{:lent, &1}) == false

    refresh(root, pool)
    assert Warm.lend(pool.warm, root, &{:lent, &1}) == {:lent, scratch}

    :ok = Warm.take_lock(scratch <> ".lock")
    assert Warm.lend(pool.warm, root, &{:lent, &1}) == false
    Warm.release_lock(scratch <> ".lock")
  end

  @tag scenario: "coding-loop/FR-446/S2"
  @tag subject: "coding-loop/FR-446/S2/a-slots-write"
  test "a slot's write into a dependency's git files leaves the seed whole", %{dir: dir} do
    src = Path.join(dir, "src")
    write!(src, "deps/dep_a/lib/a.ex", "a")
    write!(src, "deps/dep_a/.git/logs/HEAD", "one fetch\n")
    write!(src, "deps/dep_a/.git/objects/pack/p.pack", "pack")
    warm = Path.join(dir, "warm")
    key = Warm.key(@lock, [])
    assert Warm.ensure(warm, key, &Warm.fill(&1, src, key)) == :built

    slot = Path.join(dir, "slot")
    write!(slot, "mix.lock", @lock)
    assert Warm.seed_slot(warm, key, slot) == :hit
    log = Path.join(slot, "deps/dep_a/.git/logs/HEAD")
    File.write!(log, "another fetch\n", [:append])

    assert {:ok, _} = Warm.seed(warm, key)
    pack = "deps/dep_a/.git/objects/pack/p.pack"

    assert File.stat!(Path.join(slot, pack)).inode ==
             File.stat!(Path.join(Warm.dir(warm, key), pack)).inode
  end
end
