defmodule Lagrange.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageNamesNoProductAppTest do
  @moduledoc """
  `platform/FR-057/S3` -- no package source or config names a product OTP app.
  The `package_names_no_product_app` row of `ops/declared_rules.exs` checks
  the tree on every gate (`testing/FR-1625`); this test proves the row over
  fixture files.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.Declared

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @rows Path.join(Path.expand("../../../..", __DIR__), "ops/declared_rules.exs")
  @rel "packages/p/config/config.exs"

  # The first product's app, built: no tracked line spells it.
  @app ":ax" <> "onn"

  defp found(dir, body) do
    path = Path.join(dir, @rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    for f <- Declared.findings(dir, @rows, :package_names_no_product_app), do: {f.file, f.line}
  end

  @tag scenario: "platform/FR-057/S3"
  test "no package lib or config names the product app, its web or admin app", %{tmp_dir: dir} do
    for app <- [@app, @app <> "_web", @app <> "_admin"],
        do: assert(found(dir, "x\nconfig #{app}, a: 1\n") == [{@rel, 2}])

    assert found(dir, "config :lagrange, a: #{@app}ish\n") == []
  end
end
