defmodule Gatehouse.Tests.DepBuildsTest do
  # protects: a package build's stale or torn Hex dependencies lose their scm stamp before the directory compiles
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Tests.DepBuilds

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lock %{
    spark: {:hex, :spark, "2.7.10", "s", [:mix], [], "hexpm", "s"},
    ash: {:hex, :ash, "3.38.1", "a", [:mix], [{:spark, "~> 2.7", [hex: :spark]}], "hexpm", "a"},
    ash_backpex:
      {:hex, :ash_backpex, "0.2.0", "b", [:mix], [{:ash, "~> 3.0", [hex: :ash]}], "hexpm", "b"},
    jason: {:hex, :jason, "1.4.4", "j", [:mix], [], "hexpm", "j"}
  }

  setup %{tmp_dir: root} do
    File.write!(Path.join(root, "mix.lock"), inspect(@lock, limit: :infinity))
    package = Path.join(root, "packages/kit")
    lib = Path.join(package, "_build/test/lib")
    %{package: package, lib: lib}
  end

  defp built(lib, app, entry, at) do
    path = Path.join([lib, Atom.to_string(app), ".mix/compile.elixir_scm"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, :erlang.term_to_binary({2, {"1.20.4", ~c"29"}, Hex.SCM, entry}))
    File.touch!(path, at)
  end

  defp manifest?(lib, app),
    do: File.exists?(Path.join([lib, Atom.to_string(app), ".mix/compile.elixir_scm"]))

  test "a changed lock entry marks every dependency that reads it, not the changed one", %{
    package: package,
    lib: lib
  } do
    old_spark = put_elem(@lock.spark, 2, "2.7.9")
    built(lib, :spark, old_spark, 100)
    for app <- [:ash, :ash_backpex, :jason], do: built(lib, app, @lock[app], 200)

    assert DepBuilds.mark_stale(package, []) == %{lib => [:ash, :ash_backpex]}
    refute manifest?(lib, :ash)
    refute manifest?(lib, :ash_backpex)
    assert manifest?(lib, :spark)
    assert manifest?(lib, :jason)
  end

  test "a dependency compiled after one that reads it marks the reader", %{
    package: package,
    lib: lib
  } do
    built(lib, :spark, @lock.spark, 100)
    built(lib, :ash, @lock.ash, 300)
    built(lib, :ash_backpex, @lock.ash_backpex, 200)
    built(lib, :jason, @lock.jason, 100)

    assert DepBuilds.mark_stale(package, [{"MIX_ENV", "test"}]) == %{lib => [:ash_backpex]}
    refute manifest?(lib, :ash_backpex)
    assert manifest?(lib, :ash)
  end

  test "a git dependency older than one its app file names is marked", %{
    package: package,
    lib: lib
  } do
    git = {:git, "https://example.test/a.git", "47f0", [tag: "v1"]}
    lock = Map.put(@lock, :ash_sandbox, git)
    for {app, at} <- [spark: 100, ash: 300, ash_sandbox: 200], do: built(lib, app, lock[app], at)
    File.write!(Path.join(package, "mix.lock"), inspect(lock, limit: :infinity))
    File.mkdir_p!(Path.join(lib, "ash_sandbox/ebin"))
    app = {:application, :ash_sandbox, [applications: [:kernel, :ash]]}

    File.write!(
      Path.join(lib, "ash_sandbox/ebin/ash_sandbox.app"),
      :io_lib.format("~p.~n", [app])
    )

    assert DepBuilds.mark_stale(package, []) == %{lib => [:ash_sandbox]}
    refute manifest?(lib, :ash_sandbox)
  end

  test "a build compiled in order marks nothing", %{package: package, lib: lib} do
    for {app, at} <- [spark: 100, jason: 100, ash: 200, ash_backpex: 300],
        do: built(lib, app, @lock[app], at)

    assert DepBuilds.mark_stale(package, []) == %{lib => []}
    assert Enum.all?(Map.keys(@lock), &manifest?(lib, &1))
  end

  defp ebin(lib, app, modules, beams) do
    dir = Path.join([lib, Atom.to_string(app), "ebin"])
    File.mkdir_p!(dir)
    app_file = {:application, app, [vsn: ~c"1.0.0", modules: modules]}
    File.write!(Path.join(dir, "#{app}.app"), :io_lib.format("~p.~n", [app_file]))
    for module <- beams, do: File.write!(Path.join(dir, "#{module}.beam"), "")
  end

  @tag scenario: "testing/FR-1731/S1"
  test "a build missing a beam its app file names marks it and its readers", %{
    package: package,
    lib: lib
  } do
    for {app, at} <- [spark: 100, jason: 100, ash: 200, ash_backpex: 300],
        do: built(lib, app, @lock[app], at)

    ebin(lib, :spark, [:spark, :spark_dsl, Spark.Dsl], [Spark.Dsl])
    ebin(lib, :jason, [:jason], [:jason])

    assert DepBuilds.mark_stale(package, []) == %{lib => [:ash, :ash_backpex, :spark]}
    refute manifest?(lib, :spark)
    assert manifest?(lib, :jason)
  end

  test "MIX_BUILD_PATH names the one build it reads", %{package: package, tmp_dir: root} do
    lib = Path.join(root, "elsewhere/lib")
    built(lib, :spark, put_elem(@lock.spark, 2, "2.7.9"), 100)
    built(lib, :ash, @lock.ash, 200)

    assert DepBuilds.mark_stale(package, [{"MIX_BUILD_PATH", Path.join(root, "elsewhere")}]) ==
             %{lib => [:ash]}
  end

  # protects: a gate step that marks a package build while another step's mix
  # compiles its deps there, which fails that mix on its own recheck
  test "it marks nothing while a mix holds the build's lock, and judges what that mix left", %{
    package: package,
    lib: lib
  } do
    built(lib, :spark, put_elem(@lock.spark, 2, "2.7.9"), 100)
    for app <- [:ash, :ash_backpex, :jason], do: built(lib, app, @lock[app], 200)

    capture_io(:stderr, fn ->
      marking =
        Mix.Project.with_build_lock([deps_build_path: Path.dirname(lib)], fn ->
          task = Task.async(fn -> DepBuilds.mark_stale(package, [{"MIX_ENV", "test"}]) end)
          assert Task.yield(task, 500) == nil
          assert manifest?(lib, :ash)

          for {app, at} <- [spark: 300, ash: 400, ash_backpex: 500],
              do: built(lib, app, @lock[app], at)

          task
        end)

      assert Task.await(marking) == %{lib => []}
    end)

    assert Enum.all?([:spark, :ash, :ash_backpex], &manifest?(lib, &1))
  end
end
