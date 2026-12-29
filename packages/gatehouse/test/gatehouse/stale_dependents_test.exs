defmodule Gatehouse.StaleDependentsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.StaleDependents

  @lock %{
    spark: {:hex, :spark, "2.7.10", "h", [:mix], [], "hexpm", "h"},
    ash: {:hex, :ash, "3.38.0", "h", [:mix], [{:spark, "~> 2.7", [hex: :spark]}], "hexpm", "h"},
    ash_sql:
      {:hex, :ash_sql, "0.3.0", "h", [:mix], [{:ash, "~> 3.0", [hex: :ash]}], "hexpm", "h"},
    jason: {:hex, :jason, "1.4.4", "h", [:mix], [], "hexpm", "h"}
  }

  defp build(lib, app, entry, mtime) do
    dir = Path.join(lib, to_string(app))
    File.mkdir_p!(Path.join(dir, ".mix"))
    File.mkdir_p!(Path.join(dir, "ebin"))
    manifest = {2, {System.version(), :erlang.system_info(:otp_release)}, Mix.SCM.Hex, entry}
    File.write!(Path.join(dir, ".mix/compile.elixir_scm"), :erlang.term_to_binary(manifest))
    File.write!(Path.join(dir, "ebin/#{app}.app"), "")
    File.touch!(Path.join(dir, "ebin/#{app}.app"), mtime)
  end

  defp marked(lib, lock), do: lib |> StaleDependents.mark_lib(lock) |> Enum.map(&Path.basename/1)

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.StaleDependents/lock-moved-below"
  test "a dependency due a rebuild marks every build above it and nothing beside it", %{
    tmp_dir: lib
  } do
    build(lib, :spark, put_elem(@lock.spark, 2, "2.7.9"), 100)
    for app <- [:ash, :ash_sql, :jason], do: build(lib, app, @lock[app], 200)

    assert marked(lib, @lock) == ["ash", "ash_sql"]
    refute File.exists?(Path.join(lib, "ash/.mix/compile.elixir_scm"))
    assert File.exists?(Path.join(lib, "jason/.mix/gatehouse.deps_lock"))
    assert marked(lib, @lock) == []
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.StaleDependents/rebuilt-below"
  test "a build older than one rebuilt below it is marked, and every build above it", %{
    tmp_dir: lib
  } do
    build(lib, :spark, @lock.spark, 300)
    build(lib, :ash, @lock.ash, 200)
    build(lib, :ash_sql, @lock.ash_sql, 400)
    build(lib, :jason, @lock.jason, 100)

    assert marked(lib, @lock) == ["ash", "ash_sql"]
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.StaleDependents/stamp-outlives-touch"
  test "a stamp written against one lock marks its build once the lock below moves", %{
    tmp_dir: lib
  } do
    for app <- Map.keys(@lock), do: build(lib, app, @lock[app], 100)
    assert marked(lib, @lock) == []

    moved = %{@lock | spark: put_elem(@lock.spark, 2, "2.7.11")}
    build(lib, :spark, moved.spark, 100)

    assert marked(lib, moved) == ["ash", "ash_sql"]
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Gatehouse.StaleDependents/git-entry-reads-its-app"
  test "a git dependency is marked once a dependency its app file names moves", %{tmp_dir: lib} do
    lock = Map.put(@lock, :ash_sandbox, {:git, "https://example.test/a.git", "47f0", [tag: "v1"]})
    for app <- Map.keys(lock), do: build(lib, app, lock[app], 100)
    app = {:application, :ash_sandbox, [applications: [:kernel, :ash], modules: []]}
    file = Path.join(lib, "ash_sandbox/ebin/ash_sandbox.app")
    File.write!(file, :io_lib.format("~p.~n", [app]))
    File.touch!(file, 100)
    assert marked(lib, lock) == []

    moved = %{lock | ash: put_elem(lock.ash, 2, "3.42.1")}
    build(lib, :ash, moved.ash, 100)

    assert marked(lib, moved) == ["ash_sandbox", "ash_sql"]
  end
end
