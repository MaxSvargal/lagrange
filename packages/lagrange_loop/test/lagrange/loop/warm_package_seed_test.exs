# protects: coding-loop/FR-1600 a warm seed keeps each package's dependency builds under the package's key, a slot holding the package at that key gets them, and the watch builds them per package
defmodule Lagrange.Loop.WarmPackageSeedTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Warm

  @lock ~s(%{\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)
  @new ~s(%{\n  "dep_a": {:hex, :dep_a, "1.1.0"},\n}\n)
  @configured "import Config\nconfig :dep_a, mode: :fast\n"
  @reconfigured "import Config\nconfig :dep_a, mode: :slow\n"
  @mix_exs "defmodule Pkg.MixProject do\nend\n"

  # A mix stand-in: `compile`, `deps.compile` and `deps.loadpaths` build
  # `dep_a` into the project's `_build` only when it is not there, telling the
  # test, as Mix builds a dependency it finds unbuilt; `broken` fails to build.
  defp mix(test) do
    fn
      ["nice", "-n", "19", _mix | args], dir, env ->
        send(test, {:niced, ["mix" | args]})
        mix(test).(["mix" | args], dir, env)

      ["mix" | args], dir, env ->
        send(test, {:mix, args, dir, env})

        cond do
          args == ["deps.get"] ->
            write!(dir, "deps/dep_a/lib/a.ex", "a")
            write!(dir, "deps/dep_a/priv/data.txt", "data")
            {"", 0}

          args in [["deps.compile"], ["deps.loadpaths"]] and Path.basename(dir) == "broken" ->
            {"** (Mix) broken", 1}

          args in [["compile"], ["deps.compile"], ["deps.loadpaths"]] ->
            unless File.exists?(Path.join(dir, "_build/test/lib/dep_a/ebin/dep_a.app")) do
              built!(dir, deps_dir(dir, env))
              send(test, {:compiled_dep, dir})
            end

            {"", 0}

          true ->
            {"", 0}
        end
    end
  end

  defp deps_dir(dir, env) do
    shared = Path.expand("../../deps", dir)

    cond do
      path = List.keyfind(env, "MIX_DEPS_PATH", 0) -> elem(path, 1)
      File.dir?(shared) -> shared
      true -> Path.join(dir, "deps")
    end
  end

  # `dep_a` built in the project at `dir` with Mix's absolute `priv` link.
  defp built!(dir, deps) do
    lib = Path.join(dir, "_build/test/lib/dep_a")
    write!(lib, "ebin/dep_a.app", "app")
    File.ln_s!(Path.join(deps, "dep_a/priv"), Path.join(lib, "priv"))
  end

  # A prepared checkout's stand-in: the root and `packages/pkg` built, with
  # the package's own app and a path dependency, neither of them seeded.
  defp source!(dir) do
    src = Path.join(dir, "source")
    write!(src, "mix.lock", @lock)
    write!(src, "deps/dep_a/lib/a.ex", "a")
    write!(src, "deps/dep_a/priv/data.txt", "data")
    write!(src, "packages/pkg/mix.exs", @mix_exs)
    write!(src, "packages/pkg/config/config.exs", @configured)
    built!(src, Path.join(src, "deps"))
    built!(Path.join(src, "packages/pkg"), Path.join(src, "deps"))
    write!(src, "packages/pkg/_build/test/lib/pkg/ebin/pkg.app", "the package's own app")
    write!(src, "packages/pkg/_build/test/lib/path_dep/ebin/path_dep.app", "a path dependency")
    src
  end

  defp slot!(dir, config) do
    slot = Path.join(dir, "slot")
    write!(slot, "mix.lock", @lock)
    write!(slot, "packages/pkg/mix.exs", @mix_exs)
    write!(slot, "packages/pkg/config/config.exs", config)
    write!(slot, "packages/other/mix.exs", @mix_exs)
    slot
  end

  defp seeded!(dir) do
    warm = Path.join(dir, "warm")
    src = source!(dir)
    key = Warm.key_of_dir(src)
    assert :built = Warm.ensure(warm, key, &Warm.fill(&1, src, key))
    {warm, key}
  end

  @tag scenario: "coding-loop/FR-1600/S1"
  test "a slot seeded at a package's key holds its dependency build and compiles no dependency",
       %{dir: dir} do
    {warm, key} = seeded!(dir)
    slot = slot!(dir, @configured)

    assert :hit = Warm.seed_slot(warm, key, slot)
    pkg = Path.join(slot, "packages/pkg")
    lib = Path.join(pkg, "_build/test/lib/dep_a")
    assert File.read!(Path.join(lib, "ebin/dep_a.app")) == "app"

    priv = Path.join(lib, "priv")
    assert {:ok, %File.Stat{type: :symlink}} = File.lstat(priv)
    {:ok, target} = :file.read_link(priv)
    assert String.starts_with?(to_string(target), slot <> "/"), "priv points at #{target}"
    assert File.read!(Path.join(priv, "data.txt")) == "data"

    refute File.exists?(Path.join(pkg, "_build/test/lib/pkg"))
    refute File.exists?(Path.join(pkg, "_build/test/lib/path_dep"))

    mix(self()).(["mix", "compile"], pkg, [{"MIX_ENV", "test"}])
    refute_received {:compiled_dep, _}
  end

  @tag scenario: "coding-loop/FR-1600/S2"
  test "a package at another key or absent from the seed builds as before", %{dir: dir} do
    {warm, key} = seeded!(dir)
    slot = slot!(dir, @reconfigured)
    write!(slot, "packages/pkg/mix.lock", @new)

    assert :hit = Warm.seed_slot(warm, key, slot)
    assert File.read!(Path.join(slot, "_build/test/lib/dep_a/ebin/dep_a.app")) == "app"

    run = mix(self())

    for name <- ["pkg", "other"] do
      pkg = Path.join(slot, "packages/" <> name)
      refute File.exists?(Path.join(pkg, "_build")), "#{name} got a seeded build"
      run.(["mix", "compile"], pkg, [{"MIX_ENV", "test"}])
      assert_received {:compiled_dep, ^pkg}
    end
  end

  @tag scenario: "coding-loop/FR-1600/S3"
  test "the watch builds each package's dependencies into the seed and keeps them for the next key",
       %{dir: dir} do
    root =
      repo!(dir, %{},
        files: %{
          "mix.lock" => @lock,
          ".gitignore" => "deps/\n_build/\n",
          "packages/pkg/mix.exs" => @mix_exs,
          "packages/broken/mix.exs" => @mix_exs
        }
      )

    pool = %{dir: Path.join(dir, "slots"), size: 1, warm: Path.join(dir, "warm")}
    warm = [start: fn fun -> fun.() end, cmd: mix(self())]
    scratch = Path.join([pool.warm, ".scratch", "product"])
    pkg = Path.join(scratch, "packages/pkg")

    tick(root, slots: pool, warm: warm)
    key = Warm.key_of_commit(root, "main")
    assert {:ok, %{dir: seed}} = Warm.seed(pool.warm, key)

    assert_received {:mix, ["deps.compile"], ^pkg, env}
    assert {"MIX_ENV", "test"} in env
    assert {"MIX_DEPS_PATH", Path.join(scratch, "deps")} in env
    assert_received {:compiled_dep, ^pkg}
    assert_received {:mix, ["deps.compile"], _broken, _}

    assert File.read!(Path.join(seed, "packages/pkg/_build/test/lib/dep_a/ebin/dep_a.app")) ==
             "app"

    assert File.read!(Path.join(seed, "packages/pkg/KEY")) == Warm.key(@lock, [])
    refute File.exists?(Path.join(seed, "packages/broken"))

    write!(root, "mix.lock", @new)
    git!(root, ["commit", "-q", "-am", "bump dep_a"])
    tick(root, slots: pool, warm: warm)
    new = Warm.key_of_commit(root, "main")
    assert {:ok, %{dir: seed}} = Warm.seed(pool.warm, new)
    assert_received {:mix, ["deps.loadpaths"], ^pkg, _}
    refute_received {:compiled_dep, ^pkg}
    assert File.read!(Path.join(seed, "packages/pkg/KEY")) == Warm.key(@new, [])
  end
end
