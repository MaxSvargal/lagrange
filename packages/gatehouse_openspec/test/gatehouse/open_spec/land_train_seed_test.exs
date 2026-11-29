defmodule Gatehouse.OpenSpec.LandTrainSeedTest do
  # protects: a train's checkout starts from a warm build at the base's lock, a stale seed is refreshed and never used, deps.get runs only on a lock difference, and the event line names each step's compile seconds and files (coding-loop/FR-951)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land.Seed

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    {:ok, calls} = Agent.start_link(fn -> [] end)
    on_exit(fn -> if Process.alive?(calls), do: Agent.stop(calls) end)
    {:ok, dir: dir, calls: calls, warm: Path.join(dir, "warm")}
  end

  # A repository with a lock and three sources on `main`.
  defp repo(dir, name, lock \\ "lock-v1\n") do
    root = Path.join(dir, name)
    put(root, "mix.lock", lock)
    for f <- ~w(a b c), do: put(root, "lib/#{f}.ex", "# #{f} v1\n")
    git_init(root)
    commit(root, "init")
    root
  end

  # A train worktree on `train/NAME` over `main` whose merged lanes change `edits` and the lock.
  defp train(root, dir, name, edits, lock \\ nil) do
    wt = Path.join([dir, "wt", name])
    git(root, ["worktree", "add", "-q", "-b", "train/" <> name, wt, "main"])
    for f <- edits, do: put(wt, "lib/#{f}.ex", "# #{f} #{name}\n")
    if lock, do: put(wt, "mix.lock", lock)
    if edits != [] or lock, do: commit(wt, "lanes of " <> name)
    wt
  end

  # A stand-in for `mix`. It records `{dir, env, args}`; `deps.get` writes a dependency stamped with the
  # lock it read, `compile` writes the build, and reports the files a warm build would compile: those
  # that differ from the seed's (`SEED` marker file in `_build`), every file in a cold one.
  defp mix(calls, opts \\ []) do
    fn dir, env, args ->
      Agent.update(calls, &[{dir, env, args} | &1])
      if delay = opts[:delay], do: Process.sleep(delay)

      case args do
        ["deps.get"] ->
          lock = File.read!(Path.join(dir, "mix.lock"))
          File.mkdir_p!(Path.join(dir, "deps/dep"))
          File.write!(Path.join(dir, "deps/dep/stamp"), lock)
          {"Resolving\n", 0}

        ["compile"] ->
          build = Path.join([dir, "_build", env, "lib/app"])
          warm? = File.exists?(Path.join(build, "SEED"))

          changed =
            for f <- ~w(a b c),
                warm? == false or
                  File.read!(Path.join(dir, "lib/#{f}.ex")) != File.read!(Path.join(build, f)),
                do: f

          File.mkdir_p!(build)
          for f <- ~w(a b c), do: File.cp!(Path.join(dir, "lib/#{f}.ex"), Path.join(build, f))
          File.write!(Path.join(build, "SEED"), "")
          {"Compiling #{length(changed)} files (.ex)\n", 0}
      end
    end
  end

  defp calls(agent), do: agent |> Agent.get(& &1) |> Enum.reverse()
  defp in_dir(calls, dir, args), do: Enum.filter(calls, &match?({^dir, _, ^args}, &1))

  # The seed built for `root`'s base: what a train of an earlier moment left in the store.
  defp seeded(ctx, root) do
    wt = train(root, ctx.dir, "earlier", [])
    assert {:ok, %{seed: :refreshed}} = prepare(ctx, root, wt)
    Agent.update(ctx.calls, fn _ -> [] end)
  end

  defp prepare(ctx, root, wt, opts \\ []) do
    Seed.prepare(
      root,
      "main",
      wt,
      [warm: ctx.warm, mix: mix(ctx.calls), relocate: fn _, _, _ -> :ok end] ++ opts
    )
  end

  @tag scenario: "coding-loop/FR-951/S1"
  test "a train with an unchanged lock compiles only the lanes' files", ctx do
    root = repo(ctx.dir, "repo")
    seeded(ctx, root)
    wt = train(root, ctx.dir, "t1", ~w(a b))

    assert {:ok, %{seed: :hit, deps_get: false, key: key}} = prepare(ctx, root, wt)
    assert is_binary(key)
    assert in_dir(calls(ctx.calls), wt, ["deps.get"]) == []
    assert calls(ctx.calls) == []

    mix = mix(ctx.calls)
    assert {"Compiling 2 files (.ex)\n", 0} = mix.(wt, "dev", ["compile"])
    assert {"Compiling 0 files (.ex)\n", 0} = mix.(wt, "dev", ["compile"])
  end

  @tag scenario: "coding-loop/FR-951/S2"
  test "a stale seed is refreshed for the base's lock, not used", ctx do
    old = repo(ctx.dir, "old", "lock-v0\n")
    seeded(ctx, old)
    root = repo(ctx.dir, "repo")
    wt = train(root, ctx.dir, "t2", ~w(a))

    assert {:ok, %{seed: :refreshed, deps_get: false}} = prepare(ctx, root, wt)

    # The refresh ran in the store, for the base's lock; the worktree seeded from it alone.
    refreshed = calls(ctx.calls) |> Enum.filter(&match?({_, _, ["deps.get"]}, &1))
    assert [{store_dir, _, _}] = refreshed
    assert String.starts_with?(store_dir, ctx.warm)
    assert File.read!(Path.join(wt, "deps/dep/stamp")) == "lock-v1\n"
    assert Seed.event_fields(%{seed: :refreshed, deps_get: false}, []) =~ "seed=refreshed"
  end

  @tag scenario: "coding-loop/FR-951/S3"
  test "a lane that moves the lock runs deps.get once, in the worktree", ctx do
    root = repo(ctx.dir, "repo")
    seeded(ctx, root)
    wt = train(root, ctx.dir, "t3", ~w(b), "lock-v2\n")

    assert {:ok, %{seed: :hit, deps_get: true}} = prepare(ctx, root, wt)
    assert [_one] = in_dir(calls(ctx.calls), wt, ["deps.get"])
    assert File.read!(Path.join(wt, "deps/dep/stamp")) == "lock-v2\n"
  end

  @tag scenario: "coding-loop/FR-951/S4"
  test "two trains refreshing at once do not both build", ctx do
    one = repo(ctx.dir, "one")
    two = repo(ctx.dir, "two")
    wt1 = train(one, ctx.dir, "a", ~w(a))
    wt2 = train(two, ctx.dir, "b", ~w(b))
    slow = mix(ctx.calls, delay: 150)

    run = fn root, wt ->
      Seed.prepare(root, "main", wt,
        warm: ctx.warm,
        mix: slow,
        relocate: fn _, _, _ -> :ok end,
        wait_ms: 20
      )
    end

    tasks = [Task.async(fn -> run.(one, wt1) end), Task.async(fn -> run.(two, wt2) end)]
    results = Enum.map(tasks, &Task.await(&1, 30_000))

    assert [{:ok, %{seed: :hit}}, {:ok, %{seed: :refreshed}}] =
             Enum.sort_by(results, fn {:ok, r} -> r.seed end)

    builds = Enum.filter(calls(ctx.calls), &match?({_, _, ["deps.get"]}, &1))
    assert length(builds) == 1
    assert File.read!(Path.join(wt1, "deps/dep/stamp")) == "lock-v1\n"
    assert File.read!(Path.join(wt2, "deps/dep/stamp")) == "lock-v1\n"
  end

  @tag scenario: "coding-loop/FR-951/S3"
  test "the event line names each step's compile seconds and files", ctx do
    root = repo(ctx.dir, "repo")
    seeded(ctx, root)
    wt = train(root, ctx.dir, "t5", ~w(a b), "lock-v2\n")
    {:ok, prepared} = prepare(ctx, root, wt)

    {:ok, ticks} = Agent.start_link(fn -> [0, 7_000, 7_000, 12_000] end)
    clock = fn -> Agent.get_and_update(ticks, fn [t | rest] -> {t, rest ++ [t]} end) end
    opts = [mix: mix(ctx.calls), clock: clock]

    assert {:ok, %{files: 2, seconds: 7} = cheap} = Seed.step(:cheap_check, wt, "dev", opts)
    assert {:ok, %{files: 0, seconds: 0} = approvals} = Seed.step(:approvals, wt, "dev", opts)

    assert Seed.event_fields(prepared, [cheap, approvals]) ==
             "seed=hit deps_get=1 cheap_check_compile_s=7 cheap_check_files=2 " <>
               "approvals_compile_s=0 approvals_files=0"
  end
end
