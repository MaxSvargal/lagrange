defmodule Lagrange.Engine.KeyTest do
  @moduledoc """
  `engine/FR-404`: one hash in the engine, `Lagrange.Engine.Digest`. The
  `engine_one_hash` row of `ops/declared_rules.exs` checks the tree on every
  gate (`testing/FR-1625`); this test proves the row over fixture files.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.Declared

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @rows Path.join(Path.expand("../../../../..", __DIR__), "ops/declared_rules.exs")
  @engine "packages/lagrange_engine/lib/lagrange/engine"

  defp found(dir, files) do
    for {rel, body} <- files do
      path = Path.join([dir, @engine, rel])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    for f <- Declared.findings(dir, @rows, :engine_one_hash), do: {f.file, f.line}
  end

  @tag subject: "Lagrange.Engine.Digest#only_hash"
  test "no engine module but digest.ex calls :crypto.hash", %{tmp_dir: dir} do
    assert found(dir, %{"digest.ex" => ":crypto.hash(:sha256, x)\n"}) == []

    assert found(dir, %{"store/key.ex" => "a\n:crypto.hash(:sha256, x)\n"}) ==
             [{@engine <> "/store/key.ex", 2}]
  end
end
