defmodule AxonnApp.ExtensionsTest do
  use ExUnit.Case, async: true

  test "the migration creates the six extensions once, tolerating a server that refuses one" do
    assert AxonnApp.Extensions.postgres() ==
             ~w(vector pg_trgm citext btree_gist unaccent ltree)

    {"axonn_extensions", 1, install, uninstall} = AxonnApp.Extensions.Migration.extension()
    sql = install.(0)
    assert sql =~ "EXCEPTION WHEN insufficient_privilege OR feature_not_supported"
    for name <- AxonnApp.Extensions.postgres(), do: assert(sql =~ "'#{name}'")
    assert install.(1) == ""
    assert uninstall.(0) == ""
  end

  test "the probe and the wiring check are run by name from the application's root" do
    assert AxonnApp.Probe.command() =~ "AxonnApp.Probe.main()"
    assert AxonnApp.Wiring.command() =~ "AxonnApp.Wiring.main()"
  end
end
