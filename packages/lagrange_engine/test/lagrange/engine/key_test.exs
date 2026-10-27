defmodule Lagrange.Engine.KeyTest do
  @moduledoc "`engine/FR-404`: one hash in the engine, `Lagrange.Engine.Digest`."
  use ExUnit.Case, async: true

  @engine Path.expand("../../../lib/lagrange/engine", __DIR__)

  @tag subject: "Lagrange.Engine.Digest#only_hash"
  test "no engine module but digest.ex calls :crypto.hash" do
    assert File.dir?(@engine)

    offenders =
      for path <- Path.wildcard(Path.join(@engine, "**/*.ex")),
          Path.relative_to(path, @engine) != "digest.ex",
          File.read!(path) =~ ":crypto.hash",
          do: Path.relative_to(path, @engine)

    assert offenders == []
  end
end
