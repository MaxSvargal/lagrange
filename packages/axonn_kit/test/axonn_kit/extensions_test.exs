defmodule AxonnKit.ExtensionsTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  test "a generated Repo installs ash-functions and the platform's six extensions" do
    assert AxonnKit.Extensions.installed() ==
             ~w(ash-functions vector pg_trgm citext btree_gist unaccent ltree)
  end

  test "axonn_kit.gen.backend writes them into the Repo" do
    igniter = Igniter.compose_task(test_project(), "axonn_kit.gen.backend", [])
    {:ok, {_igniter, source, _zipper}} = Igniter.Project.Module.find_module(igniter, Test.Repo)

    assert Rewrite.Source.get(source, :content) =~
             ~r/def installed_extensions,\s+do: #{Regex.escape(inspect(AxonnKit.Extensions.installed()))}/
  end
end
