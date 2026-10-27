defmodule LagrangeApp.ExtensionsTest do
  use ExUnit.Case, async: true

  test "the migration creates the six extensions once, tolerating a server that refuses one" do
    assert LagrangeApp.Extensions.postgres() ==
             ~w(vector pg_trgm citext btree_gist unaccent ltree)

    {"axonn_extensions", 1, install, uninstall} = LagrangeApp.Extensions.Migration.extension()
    sql = install.(0)
    assert sql =~ "EXCEPTION WHEN insufficient_privilege OR feature_not_supported"
    for name <- LagrangeApp.Extensions.postgres(), do: assert(sql =~ "'#{name}'")
    assert install.(1) == ""
    assert uninstall.(0) == ""
  end

  test "the probe and the wiring check are run by name from the application's root" do
    assert LagrangeApp.Probe.command() =~ "LagrangeApp.Probe.main()"
    assert LagrangeApp.Wiring.command() =~ "LagrangeApp.Wiring.main()"
  end
end
