# protects: coding-loop/FR-446 a warm seed per lock key is built once by one writer, read only when whole, built by the watch when a landing moves the lock, and pruned to the newest keys sparing a live slot's
defmodule Lagrange.Loop.WarmSeedTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{ServiceUnit, Warm}

  @old ~s(%{\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)
  @new ~s(%{\n  "dep_a": {:hex, :dep_a, "1.1.0"},\n}\n)

  # A prepared checkout's stand-in: deps and the dependency's build.
  defp source!(dir, name) do
    src = Path.join(dir, name)
    write!(src, "deps/dep_a/lib/a.ex", String.duplicate("a", 100))
    write!(src, "_build/test/lib/dep_a/ebin/a.beam", "beam")
    write!(src, "_build/test/lib/app/ebin/app.beam", "project app, not seeded")
    src
  end

  defp mix_stub(test) do
    fn
      ["nice", "-n", "19", mix | args], dir, env ->
        send(test, {:niced, [mix | args]})
        mix_stub(test).(["mix" | args], dir, env)

      ["mix" | args], dir, _env ->
        send(test, {:mix, args, dir})
        if args == ["deps.get"], do: write!(dir, "deps/dep_a/lib/a.ex", "a")
        if args == ["compile"], do: write!(dir, "_build/test/lib/dep_a/ebin/a.beam", "b")
        {"", 0}
    end
  end

  @tag scenario: "coding-loop/FR-2144/S1"
  test "a read-only file already in the slot is replaced by the seed's", %{dir: dir} do
    from = Path.join(dir, "seed/deps/dep_a/.git/objects/pack/p.idx")
    to = Path.join(dir, "slot/deps/dep_a/.git/objects/pack/p.idx")
    write!(Path.join(dir, "seed"), "deps/dep_a/.git/objects/pack/p.idx", "seed")
    write!(Path.join(dir, "slot"), "deps/dep_a/.git/objects/pack/p.idx", "stale")
    File.chmod!(from, 0o444)
    File.chmod!(to, 0o444)

    assert Warm.link_file(from, to) == :ok
    assert File.read!(to) == "seed"
    assert File.stat!(to).inode == File.stat!(from).inode
  end

  @tag scenario: "coding-loop/FR-446/S1"
  test "two writers of a new key build it once; the key moves with the lock and the toolchain",
       %{dir: dir} do
    warm = Path.join(dir, "warm")
    src = source!(dir, "src")
    old = Warm.key(@old, [])
    key = Warm.key(@new, [])
    assert key != old
    assert Warm.key(@new, [], elixir: "1.19.0") != Warm.key(@new, [], elixir: "1.20.0")
    assert Warm.key(@new, [], otp: "28") != Warm.key(@new, [], otp: "29")
    assert Warm.key(@new, [], env: "dev") != key
    config = ~s(import Config\nconfig :dep_a, mode: :fast\n)
    assert Warm.key(@new, [{"config.exs", config}]) != key
    assert Warm.key(@new, [{"runtime.exs", "import Config\nconfig :app, x: 1\n"}]) == key

    test = self()

    # The builder holds the lock until the test says go; the other writer
    # finds it busy and waits until the test lets it read again.
    build = fn seed ->
      send(test, {:building, self()})

      receive do
        :go -> Warm.fill(seed, src, key)
      end
    end

    busy = fn _ms ->
      send(test, {:busy, self()})

      receive do
        :retry -> :ok
      end
    end

    tasks =
      for _ <- [1, 2],
          do: Task.async(fn -> Warm.ensure(warm, key, build, sleep: busy, wait_ms: 20) end)

    assert_receive {:building, builder}
    assert_receive {:busy, waiter}
    send(builder, :go)
    {[first], [second]} = Enum.split_with(tasks, &(&1.pid == builder))
    assert Task.await(first) == :built
    send(waiter, :retry)
    assert Task.await(second) == :present
    refute_received {:building, _}
    refute_received {:busy, _}
    assert {:ok, %{source: ^src}} = Warm.seed(warm, key)
  end

  # The kernel holds a key's lock for its taker: a lock file left by a dead
  # holder, empty or naming its pid, is taken, and a second taker is busy.
  @tag scenario: "coding-loop/FR-446/S1"
  test "a key's lock left by a dead holder is taken; a held one is busy", %{dir: dir} do
    lock = Path.join(dir, "key.lock")

    File.write!(lock, "")
    assert Warm.take_lock(lock) == :ok
    assert File.read!(lock) == System.pid()
    assert Warm.take_lock(lock) == :busy
    Warm.release_lock(lock)
    assert Warm.take_lock(lock) == :ok
    Warm.release_lock(lock)

    {dead, 0} = System.cmd("sh", ["-c", "echo $$"])
    File.write!(lock, dead)
    assert Warm.take_lock(lock) == :ok
    assert File.read!(lock) == System.pid()

    assert Warm.take_lock(lock) == :busy
    Warm.release_lock(lock)
  end

  @tag scenario: "coding-loop/FR-446/S2"
  test "a half-written or damaged seed is not read and is built again whole", %{dir: dir} do
    warm = Path.join(dir, "warm")
    src = source!(dir, "src")
    half = Warm.key(@old, [])
    damaged = Warm.key(@new, [])

    write!(Warm.dir(warm, half), "deps/dep_a/lib/a.ex", "half")
    assert :built = Warm.ensure(warm, damaged, &Warm.fill(&1, src, damaged))
    File.write!(Path.join(Warm.dir(warm, damaged), "deps/dep_a/lib/a.ex"), "short")

    for key <- [half, damaged] do
      slot = Path.join(dir, "slot-" <> String.slice(key, 0, 6))
      File.mkdir_p!(slot)
      assert Warm.seed_slot(warm, key, slot) in [:none, :damaged]
      refute File.exists?(Path.join(slot, "deps"))

      assert :built = Warm.ensure(warm, key, &Warm.fill(&1, src, key))
      assert :hit = Warm.seed_slot(warm, key, slot)
      assert File.read!(Path.join(slot, "deps/dep_a/lib/a.ex")) == String.duplicate("a", 100)
      assert File.read!(Path.join(slot, "_build/test/lib/dep_a/ebin/a.beam")) == "beam"
      refute File.exists?(Path.join(slot, "_build/test/lib/app"))
    end
  end

  @tag scenario: "coding-loop/FR-1902/S2"
  test "a git dependency's in-tree packages are seeded in test and dev; the product's apps are not",
       %{dir: dir} do
    warm = Path.join(dir, "warm")
    src = source!(dir, "src")
    write!(src, "deps/kit/mix.exs", "kit")
    write!(src, "deps/kit/packages/kit_core/mix.exs", "kit_core")
    write!(src, "packages/own/mix.exs", "own")

    for env <- ["test", "dev"],
        app <- ["dep_a", "kit", "kit_core", "own", "app"],
        do: write!(src, "_build/#{env}/lib/#{app}/ebin/#{app}.app", env)

    key = Warm.key(@new, [])
    assert :built = Warm.ensure(warm, key, &Warm.fill(&1, src, key))
    slot = Path.join(dir, "slot")
    assert :hit = Warm.seed_slot(warm, key, slot)

    for env <- ["test", "dev"] do
      libs = Path.join(slot, "_build/#{env}/lib")
      assert Enum.sort(File.ls!(libs)) == ["dep_a", "kit", "kit_core"]
      assert File.read!(Path.join(libs, "kit_core/ebin/kit_core.app")) == env
    end
  end

  @tag scenario: "coding-loop/FR-1903/S1"
  test "a seeded slot's Mix manifests name the slot, not the seed's checkout",
       %{dir: dir} do
    warm = Path.join(dir, "warm")
    src = source!(dir, "src")
    manifest = "_build/test/lib/dep_a/.mix/compile.erlang"

    term = %{
      deps: Path.join(src, "deps"),
      root: src,
      targets: [{Path.join(src, "_build/test/lib/dep_a/ebin/a.beam"), ~c"src/a.erl"}],
      other: "/elsewhere/deps",
      near: src <> "-other/deps"
    }

    write!(src, manifest, :erlang.term_to_binary(term, [:compressed]))
    write!(src, "_build/test/lib/dep_a/.mix/compile.lock", "not a term")
    key = Warm.key(@new, [])
    assert :built = Warm.ensure(warm, key, &Warm.fill(&1, src, key))
    slot = Path.join(dir, "slot")
    assert :hit = Warm.seed_slot(warm, key, slot)

    copied = Path.join(slot, manifest)

    assert copied |> File.read!() |> :erlang.binary_to_term() == %{
             deps: Path.join(slot, "deps"),
             root: slot,
             targets: [{Path.join(slot, "_build/test/lib/dep_a/ebin/a.beam"), ~c"src/a.erl"}],
             other: "/elsewhere/deps",
             near: src <> "-other/deps"
           }

    assert File.read!(Path.join(slot, "_build/test/lib/dep_a/.mix/compile.lock")) == "not a term"
  end

  @tag scenario: "coding-loop/FR-1903/S1"
  test "a reseeded slot drops the build of a dependency the new lock no longer has",
       %{dir: dir} do
    warm = Path.join(dir, "warm")
    src = source!(dir, "src")
    key = Warm.key(@new, [])
    assert :built = Warm.ensure(warm, key, &Warm.fill(&1, src, key))
    slot = Path.join(dir, "slot")
    write!(slot, "deps/orphan/src/o.erl", "o")
    write!(slot, "packages/own/lib/own.ex", "own")

    for {app, into} <- [{"orphan", "deps/orphan/src"}, {"own", "packages/own/lib"}] do
      lib = Path.join(slot, "_build/test/lib/#{app}")
      File.mkdir_p!(lib)
      File.ln_s!(Path.relative_to(Path.join(slot, into), lib, force: true), Path.join(lib, "src"))
    end

    assert :hit = Warm.seed_slot(warm, key, slot)
    assert Gatehouse.OpenSpec.Warm.check(slot) == []
    refute File.exists?(Path.join(slot, "_build/test/lib/orphan"))
    assert File.exists?(Path.join(slot, "_build/test/lib/own/src/own.ex"))
  end

  @tag scenario: "coding-loop/FR-10191/S1"
  @tag subject: "coding-loop/FR-10191/S1/a-seeded-slot"
  test "a seeded slot's build links into a deps cache since gone read the slot's own deps",
       %{dir: dir} do
    warm = Path.join(dir, "warm")
    src = source!(dir, "src")
    write!(src, "deps/dep_a/include/a.hrl", "slot header")
    cache = Path.join(dir, "home/.cache/deps-old/deps/dep_a")
    write!(cache, "include/a.hrl", "old header")
    lib = Path.join(src, "_build/test/lib/dep_a")

    target = Path.relative_to(Path.join(cache, "include"), lib, force: true)
    File.ln_s!(target, Path.join(lib, "include"))

    key = Warm.key(@new, [])
    assert :built = Warm.ensure(warm, key, &Warm.fill(&1, src, key))
    File.rm_rf!(Path.join(dir, "home"))
    slot = Path.join(dir, "pool/slots/1")
    assert :hit = Warm.seed_slot(warm, key, slot)

    assert File.read!(Path.join(slot, "_build/test/lib/dep_a/include/a.hrl")) == "slot header"
    assert Gatehouse.OpenSpec.Warm.check(slot) == []
  end

  test "a build of another lock entry is marked stale with every locked dependency on it",
       %{dir: dir} do
    entry = fn app, vsn, deps ->
      {:hex, app, vsn, "sum", [:mix], for(d <- deps, do: {d, ">= 0.0.0", [hex: d]}), "hexpm",
       "sum"}
    end

    lock = %{
      dep_a: entry.(:dep_a, "1.1.0", []),
      dep_b: entry.(:dep_b, "1.0.0", [:dep_a]),
      dep_c: entry.(:dep_c, "1.0.0", [:dep_b]),
      dep_d: entry.(:dep_d, "1.0.0", [])
    }

    write!(dir, "mix.lock", inspect(lock))
    built = Map.put(lock, :dep_a, entry.(:dep_a, "1.0.0", []))

    manifest = &Path.join(dir, "_build/test/lib/#{&1}/.mix/compile.elixir_scm")

    for {app, built_from} <- built do
      write!(
        dir,
        Path.relative_to(manifest.(app), dir),
        :erlang.term_to_binary({2, {"1.20.4", ~c"29"}, Hex.SCM, built_from})
      )
    end

    assert Enum.sort(Warm.mark_stale(dir)) == ["dep_a", "dep_b", "dep_c"]
    refute File.exists?(manifest.(:dep_c))
    assert File.exists?(manifest.(:dep_d))
    assert Warm.mark_stale(dir) == []
  end

  @tag scenario: "coding-loop/FR-446/S2"
  test "a fill that stops part way leaves no COMPLETE", %{dir: dir} do
    warm = Path.join(dir, "warm")
    src = source!(dir, "src")
    key = Warm.key(@new, [])
    blocked = Path.join(src, "_build/test/lib/dep_a/ebin")
    File.chmod!(blocked, 0o000)

    try do
      assert_raise File.CopyError, fn -> Warm.ensure(warm, key, &Warm.fill(&1, src, key)) end
    after
      File.chmod!(blocked, 0o755)
    end

    refute File.exists?(Path.join(Warm.dir(warm, key), "COMPLETE"))
    assert Warm.seed(warm, key) == :none
  end

  @tag scenario: "coding-loop/FR-446/S3"
  test "pruning keeps the 3 newest keys and a live slot's key unused for 8 days", %{dir: dir} do
    warm = Path.join(dir, "warm")
    now = DateTime.utc_now()

    keys =
      for {age_days, n} <- Enum.with_index([8, 6, 3, 2, 1]) do
        key = "key#{n}"
        write!(Warm.dir(warm, key), "USED", "")
        at = DateTime.to_unix(now) - age_days * 86_400
        File.touch!(Path.join(Warm.dir(warm, key), "USED"), at)
        key
      end

    [live, dropped, k3, k4, k5] = keys
    assert Warm.prune(warm, [live], now) == [dropped]
    assert Enum.sort(File.ls!(warm)) == Enum.sort([live, k3, k4, k5])
  end

  @tag scenario: "coding-loop/FR-1903/S2"
  test "the watch builds the seed of a landing that changed mix.lock, once", %{dir: dir} do
    root = repo!(dir, %{}, files: %{"mix.lock" => @old})
    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: Path.join(dir, "warm")}
    test = self()
    warm = [start: fn fun -> fun.() end, cmd: mix_stub(test)]

    tick(root, slots: pool, warm: warm)
    old = Warm.key_of_commit(root, "main")
    assert {:ok, _} = Warm.seed(pool.warm, old)
    assert_received {:mix, ["compile"], _}
    {:ok, mix} = ServiceUnit.mix()
    assert_received {:niced, [^mix, "compile"]}
    assert_received {:niced, [^mix, "deps.compile"]}

    write!(root, "mix.lock", @new)
    git!(root, ["commit", "-q", "-am", "bump dep_a"])
    tick(root, slots: pool, warm: warm)
    key = Warm.key_of_commit(root, "main")
    assert key != old
    assert key == Warm.key(@new, [])
    assert {:ok, %{dir: seed}} = Warm.seed(pool.warm, key)
    assert File.read!(Path.join(seed, "deps/dep_a/lib/a.ex")) == "a"
    assert_received {:mix, ["compile"], _}

    tick(root, slots: pool, warm: warm)
    refute_received {:mix, ["compile"], _}
  end
end
