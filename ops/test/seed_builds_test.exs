defmodule Ops.SeedBuildsTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  defp beam(root, package, dep) do
    ebin = Path.join([root, package, "_build/test/lib", dep, "ebin"])
    File.mkdir_p!(ebin)
    File.write!(Path.join(ebin, "#{dep}.beam"), "built")
  end

  defp seeded?(root, package, dep),
    do: File.regular?(Path.join([root, package, "_build/test/lib", dep, "ebin/#{dep}.beam"]))

  test "a package compiles a shared Hex dependency once, never one it configures or a path one",
       %{tmp_dir: root} do
    beam(root, "packages/a", "jason")
    beam(root, "packages/a", "lagrange_kernel")
    File.mkdir_p!(Path.join(root, "packages/b"))
    File.mkdir_p!(Path.join(root, "packages/c/config"))

    File.write!(
      Path.join(root, "packages/c/config/config.exs"),
      "import Config\nconfig :jason, x: 1\n"
    )

    assert :ok = Ops.Lanes.seed_builds(root, ["packages/a", "packages/b", "packages/c"])

    assert seeded?(root, "packages/b", "jason")
    refute seeded?(root, "packages/c", "jason")
    refute seeded?(root, "packages/b", "lagrange_kernel")
  end
end
