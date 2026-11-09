defmodule Gatehouse.Maintain.DeleteTest do
  # protects: platform/FR-145 - a function only a product calls is never deleted as dead
  use ExUnit.Case, async: true

  alias Gatehouse.Maintain.Delete

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  test "with no product checkout read, no function is dead", %{tmp_dir: tmp} do
    write(
      tmp,
      ".gatehouse.exs",
      ~s([package_surface: [packages: "packages/*", consumers: ["packages/*"], products: ["tmp/canary/*"]]]\n)
    )

    write(tmp, "packages/pkg/mix.exs", "defmodule Pkg.MixProject do\nend\n")
    write(tmp, "packages/pkg/lib/pkg.ex", "defmodule DelPkg do\n  def old, do: :ok\nend\n")

    assert Delete.dead(tmp) == []

    write(tmp, "tmp/canary/shop/mix.exs", "defmodule Shop.MixProject do\nend\n")
    write(tmp, "tmp/canary/shop/lib/shop.ex", "defmodule Shop do\nend\n")

    assert [%{module: DelPkg, name: :old, arity: 0}] = Delete.dead(tmp)
  end
end
