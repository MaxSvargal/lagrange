defmodule Axonn.Engine.KeyTest do
  @moduledoc "`agents/FR-404`: one hash in the engine, `Axonn.Engine.Digest`."
  use ExUnit.Case, async: true

  @engine Path.expand("../../../lib/axonn/engine", __DIR__)

  @tag subject: "Axonn.Engine.Digest#only_hash"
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
