defmodule AxonnKit.ExtensionsTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  test "a generated Repo migrates ash-functions and the platform's six through one tolerant extension" do
    assert AxonnKit.Extensions.installed() == ["ash-functions", AxonnKit.Extensions.Migration]

    assert AxonnKit.Extensions.available() ==
             ~w(ash-functions vector pg_trgm citext btree_gist unaccent ltree)

    {"axonn_extensions", 1, install, _uninstall} = AxonnKit.Extensions.Migration.extension()
    assert install.(0) =~ "EXCEPTION WHEN insufficient_privilege OR feature_not_supported"
    assert install.(1) == ""
  end

  test "axonn_kit.gen.backend writes them into the Repo" do
    igniter = Igniter.compose_task(test_project(), "axonn_kit.gen.backend", [])
    {:ok, {_igniter, source, _zipper}} = Igniter.Project.Module.find_module(igniter, Test.Repo)
    content = Rewrite.Source.get(source, :content)

    assert content =~
             ~r/def installed_extensions,\s+do: #{Regex.escape(inspect(AxonnKit.Extensions.installed()))}/

    assert content =~ "Keyword.put(config, :installed_extensions, @available)"
  end
end
