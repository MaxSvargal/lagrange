# protects: coding-loop/FR-1633 the package seed build is measured, bounded in bytes and names what it left out
# protects: coding-loop/FR-446 a new key's seed starts from the newest whole seed and compiles only the stale dependencies
defmodule Lagrange.Loop.WarmPackageSeedCostTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Prepared, Warm}

  @lock ~s(%{\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)
  @new ~s(%{\n  "dep_a": {:hex, :dep_a, "1.1.0"},\n}\n)
  @mix_exs "defmodule Pkg.MixProject do\nend\n"
  @epoch ~U[2000-01-01 00:00:00Z]

  # A mix stand-in: a compile builds `dep_a` into the project's `_build` only
  # when it is not there, telling the test; `packages/bad` fails to build.
  defp mix(test) do
    fn
      ["nice", "-n", "19", _mix | args], dir, env ->
        send(test, {:niced, ["mix" | args], dir})
        mix(test).(["mix" | args], dir, env)

      ["mix" | args], dir, _env ->
        send(test, {:mix, args, dir})

        cond do
          args == ["deps.get"] ->
            write!(dir, "deps/dep_a/lib/a.ex", "a")
            {"", 0}

          Path.basename(dir) == "bad" ->
            {"** (Mix) bad", 1}

          args in [["compile"], ["deps.compile"], ["deps.loadpaths"]] ->
            unless File.exists?(Path.join(dir, "_build/test/lib/dep_a/ebin/dep_a.app")) do
              write!(dir, "_build/test/lib/dep_a/ebin/dep_a.app", "app")
              send(test, {:compiled_dep, dir})
            end

            {"", 0}

          true ->
            {"", 0}
        end
    end
  end

  defp product!(dir, packages) do
    files =
      Map.new(packages, &{"packages/#{&1}/mix.exs", @mix_exs})
      |> Map.merge(%{"mix.lock" => @lock, ".gitignore" => "deps/\n_build/\n"})

    repo!(dir, %{}, files: files)
  end

  defp pool(dir), do: %{dir: Path.join(dir, "slots"), size: 1, warm: Path.join(dir, "warm")}

  defp cpu do
    spent = :counters.new(1, [])

    fn ->
      :counters.add(spent, 1, 250)
      :counters.get(spent, 1)
    end
  end

  defp builds(root),
    do: for(e <- Prepared.events(root, @epoch), e["source"] == "seed_build", do: e)

  @tag scenario: "coding-loop/FR-1633/S1"
  test "the seed build is recorded", %{dir: dir} do
    root = product!(dir, ["one", "two"])
    pool = pool(dir)
    scratch = Path.join([pool.warm, ".scratch", "product"])

    tick(root, slots: pool, warm: [start: & &1.(), cmd: mix(self()), cpu: cpu()])

    for name <- ["one", "two"] do
      pkg = Path.join(scratch, "packages/" <> name)
      assert_received {:niced, ["mix", "deps.compile"], ^pkg}
    end

    assert [event] = builds(root)
    assert event["packages"] == 2
    assert event["cpu_ms"] == 250
    assert is_integer(event["wall_ms"])
    assert event["key"] == Warm.key_of_commit(root, "main")
    assert Prepared.report(Prepared.events(root, @epoch))["seed_builds"] == 1
  end

  @tag scenario: "coding-loop/FR-1633/S2"
  test "the byte bound drops the oldest key", %{dir: dir} do
    mb = 1_000_000
    now = DateTime.utc_now()

    # bound    | dropped
    for {bound, dropped} <- [{100 * mb, ["b"]}, {30 * mb, []}] do
      warm = Path.join(dir, "warm-#{bound}")

      for {key, age} <- [{"a", 3}, {"b", 2}, {"c", 1}] do
        write!(warm, "#{key}/COMPLETE", "key #{key}\nsource s\nbytes #{40 * mb}\n")
        write!(warm, "#{key}/USED", "")
        File.touch!(Path.join([warm, key, "USED"]), DateTime.to_unix(now) - age * 60)
      end

      assert Warm.prune(warm, ["a"], now, bound) == dropped
      assert File.dir?(Path.join(warm, "a")) and File.dir?(Path.join(warm, "c"))
    end
  end

  @tag scenario: "coding-loop/FR-1633/S3"
  test "a failed package is named", %{dir: dir} do
    root = product!(dir, ["good", "bad"])
    pool = pool(dir)

    log =
      capture_io(:stderr, fn ->
        tick(root, slots: pool, warm: [start: & &1.(), cmd: mix(self())])
      end)

    key = Warm.key_of_commit(root, "main")
    assert {:ok, %{dir: seed}} = Warm.seed(pool.warm, key)
    assert File.read!(Path.join(seed, "COMPLETE")) =~ ~r/^FAILED packages\/bad$/m
    assert [_] = Regex.scan(~r/packages\/bad failed/, log)
    assert File.exists?(Path.join(seed, "packages/good/_build/test/lib/dep_a/ebin/dep_a.app"))
    assert [%{"failed" => ["packages/bad"], "packages" => 1}] = builds(root)
  end

  @tag scenario: "coding-loop/FR-446/S4"
  test "a new key's seed starts from the newest whole seed and compiles no unchanged dependency",
       %{dir: dir} do
    root = product!(dir, ["pkg"])
    pool = pool(dir)
    warm = [start: & &1.(), cmd: mix(self())]
    scratch = Path.join([pool.warm, ".scratch", "product"])
    pkg = Path.join(scratch, "packages/pkg")

    tick(root, slots: pool, warm: warm)
    old = Warm.key_of_commit(root, "main")
    assert {:ok, _} = Warm.seed(pool.warm, old)
    assert_received {:compiled_dep, ^scratch}
    assert_received {:compiled_dep, ^pkg}

    File.rm_rf!(scratch)
    write!(root, "mix.lock", @new)
    git!(root, ["commit", "-q", "-am", "bump dep_a"])
    tick(root, slots: pool, warm: warm)

    new = Warm.key_of_commit(root, "main")
    assert {:ok, %{dir: seed}} = Warm.seed(pool.warm, new)
    assert_received {:mix, ["deps.loadpaths"], ^pkg}
    refute_received {:compiled_dep, _}
    assert File.exists?(Path.join(seed, "packages/pkg/_build/test/lib/dep_a/ebin/dep_a.app"))
    assert {:ok, _} = Warm.seed(pool.warm, old)
    assert %{"from" => ^old} = Enum.find(builds(root), &(&1["key"] == new))
  end
end
