defmodule Gatehouse.PackageSurfaceDropStaleTest do
  @moduledoc """
  `mix gatehouse.surface --drop-stale` drops the baseline rows that no
  longer hold and leaves every other row as it was, the baseline half of the
  host prepush's derive phase (`coding-loop/FR-389`, `testing/FR-303/S4`).
  """
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp drain do
    receive do
      {:mix_shell, _, _} -> drain()
    after
      0 -> :ok
    end
  end

  test "a row another package now calls is dropped, a row that holds and a new finding are not written",
       %{tmp_dir: root} do
    write(
      root,
      ".gatehouse.exs",
      ~s([package_surface: [packages: "packages/*", consumers: ["packages/*"]]]\n)
    )

    write(root, "packages/pkg/mix.exs", "defmodule Pkg.MixProject do\nend\n")

    write(
      root,
      "packages/pkg/lib/pkg.ex",
      "defmodule Pkg do\n  def spare, do: :ok\n  def old, do: :ok\n  def new, do: :ok\nend\n"
    )

    write(root, "packages/pkg/surface.baseline", "dead Pkg.old/0\ndead Pkg.spare/0\n")
    write(root, "packages/pkg/options.ceiling", "options 0\n")
    write(root, "packages/app/mix.exs", "defmodule App.MixProject do\nend\n")
    write(root, "packages/app/lib/app.ex", "defmodule App do\n  def go, do: Pkg.spare()\nend\n")

    assert PackageSurface.main(["--drop-stale"], root) == :ok
    drain()

    assert File.read!(Path.join(root, "packages/pkg/surface.baseline")) == "dead Pkg.old/0\n"
    assert File.read!(Path.join(root, "packages/pkg/options.ceiling")) == "options 0\n"
  end
end
