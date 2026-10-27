defmodule Ops.HowToDocsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.DocRules

  describe "deployment/FR-079/S2: a how-to names the mix task, not the tool" do
    test "every how-to is under a forbidden pattern and none breaks one" do
      root = Gatehouse.Config.root()
      how_tos = root |> Path.join("docs/how-to/**/*.md") |> Path.wildcard()
      globs = for {glob, _pattern, _why} <- DocRules.settings(root)[:forbidden], do: glob

      assert how_tos != []
      assert globs != []

      for glob <- globs do
        covered = root |> Path.join(glob) |> Path.wildcard()
        assert how_tos -- covered == [], "#{glob} leaves a how-to unchecked"
      end

      assert DocRules.forbidden(root) == []
    end
  end
end
