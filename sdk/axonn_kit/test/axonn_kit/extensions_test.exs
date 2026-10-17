defmodule AxonnKit.ExtensionsTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  @six ~w(vector pg_trgm citext btree_gist unaccent ltree)

  test "a generated Repo names the six at runtime and migrates them through one tolerant extension" do
    assert AxonnKit.Extensions.installed() ==
             ["ash-functions", AxonnKit.Extensions.Migration | @six]

    assert Jason.decode!(AxonnKit.Extensions.snapshot()) == %{"installed" => @six}

    {"axonn_extensions", 1, install, _uninstall} = AxonnKit.Extensions.Migration.extension()
    assert install.(0) =~ "EXCEPTION WHEN insufficient_privilege OR feature_not_supported"
    assert install.(1) == ""
  end

  test "axonn_kit.gen.backend writes them into the Repo" do
    igniter = Igniter.compose_task(test_project(), "axonn_kit.gen.backend", [])
    {:ok, {_igniter, source, _zipper}} = Igniter.Project.Module.find_module(igniter, Test.Repo)
    content = Rewrite.Source.get(source, :content)

    [_, list] = Regex.run(~r/def installed_extensions,\s+do: (\[.*?\])/s, content)
    assert Code.eval_string(list) |> elem(0) == AxonnKit.Extensions.installed()

    assert Igniter.exists?(igniter, AxonnKit.Extensions.snapshot_path())
  end
end
