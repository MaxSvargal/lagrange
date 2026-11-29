defmodule Lagrange.Hosting.BoundaryTest do
  @moduledoc """
  The hosting package names no product module. The `hosting_names_no_product`
  row of `ops/declared_rules.exs` checks the tree on every gate
  (`testing/FR-1625`); this test proves the row over fixture files.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.Declared

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @rows Path.join(Path.expand("../../../../..", __DIR__), "ops/declared_rules.exs")
  @rel "packages/lagrange_hosting/lib/lagrange/hosting/a.ex"

  # The first product's name, built: no tracked line spells it.
  @product "Ax" <> "onn"

  defp found(dir, body) do
    path = Path.join(dir, @rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    for f <- Declared.findings(dir, @rows, :hosting_names_no_product), do: {f.file, f.line}
  end

  test "no package module names a product module", %{tmp_dir: dir} do
    assert found(dir, "x\n#{@product}Web.Router.f()\n") == [{@rel, 2}]
    assert found(dir, "Lagrange.Hosting.f()\n#{@product}less\n") == []
  end
end
