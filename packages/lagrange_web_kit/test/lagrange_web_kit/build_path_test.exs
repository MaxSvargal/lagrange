defmodule LagrangeWebKit.BuildPathTest do
  @moduledoc "The kit run as its own project builds outside a product's deps (`platform/FR-107`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_TARGET MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE)

  defp build_path(kit) do
    File.mkdir_p!(kit)
    File.cp!(Path.expand("../../mix.exs", __DIR__), Path.join(kit, "mix.exs"))

    {path, 0} =
      System.cmd(
        "elixir",
        [
          "-e",
          "Mix.start(); Mix.Project.in_project(:lagrange_web_kit, \".\", fn _ -> IO.write(Mix.Project.build_path()) end)"
        ],
        cd: kit,
        env: Enum.map(@cleared, &{&1, nil})
      )

    path
  end

  @tag scenario: "platform/FR-107/S1"
  test "from a product's deps the kit builds under the product's _build", %{tmp_dir: tmp} do
    product = Path.join(tmp, "product")
    kit = Path.join(product, "deps/lagrange/packages/lagrange_web_kit")

    assert build_path(kit) == Path.join(product, "_build/lagrange_web_kit/dev")
  end

  @tag scenario: "platform/FR-107/S2"
  test "in the Lagrange workspace the kit builds in its own _build", %{tmp_dir: tmp} do
    workspace = Path.join(tmp, "lagrange")
    File.mkdir_p!(Path.join(workspace, "deps"))
    kit = Path.join(workspace, "packages/lagrange_web_kit")

    assert build_path(kit) == Path.join(kit, "_build/dev")
  end
end
