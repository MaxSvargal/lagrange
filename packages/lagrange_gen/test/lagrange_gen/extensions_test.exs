defmodule LagrangeGen.ExtensionsTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  @six ~w(vector pg_trgm citext btree_gist unaccent ltree)

  test "a generated Repo names the six at runtime and migrates them through one tolerant extension" do
    assert LagrangeGen.Extensions.installed() ==
             ["ash-functions", LagrangeApp.Extensions.Migration | @six]

    assert Jason.decode!(LagrangeGen.Extensions.snapshot()) == %{"installed" => @six}

    {"axonn_extensions", 1, install, _uninstall} = LagrangeApp.Extensions.Migration.extension()
    assert install.(0) =~ "EXCEPTION WHEN insufficient_privilege OR feature_not_supported"
    assert install.(1) == ""
  end

  test "lagrange_gen.gen.backend writes them into the Repo" do
    igniter = Igniter.compose_task(test_project(), "lagrange_gen.gen.backend", [])
    {:ok, {_igniter, source, _zipper}} = Igniter.Project.Module.find_module(igniter, Test.Repo)
    content = Rewrite.Source.get(source, :content)

    [_, list] = Regex.run(~r/def installed_extensions,\s+do: (\[.*?\])/s, content)
    assert Code.eval_string(list) |> elem(0) == LagrangeGen.Extensions.installed()

    assert Igniter.exists?(igniter, LagrangeGen.Extensions.snapshot_path())
  end
end
