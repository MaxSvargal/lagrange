defmodule Ops.StarterSeedBuildTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp build(lib, app, manifest) do
    dir = Path.join([lib, app, ".mix"])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "compile.elixir_scm"), manifest)
  end

  @tag subject: "Ops.Starter/seed-replaces-other-builds"
  test "a starter build at another manifest than the umbrella's is replaced, a same one kept", %{
    tmp_dir: root
  } do
    dir = Path.join(root, "tmp/starter")
    from = Path.join(root, "_build/test/lib")
    to = Path.join(dir, "_build/test/lib")

    for app <- ~w(spark jason) do
      File.mkdir_p!(Path.join(root, "deps/" <> app))
      build(from, app, "current")
    end

    build(to, "spark", "older")
    build(to, "jason", "current")
    File.write!(Path.join(to, "jason/kept"), "")

    Ops.Starter.seed_build(root, dir, "test")

    assert File.read!(Path.join(to, "spark/.mix/compile.elixir_scm")) == "current"
    assert File.exists?(Path.join(to, "jason/kept"))
  end
end
