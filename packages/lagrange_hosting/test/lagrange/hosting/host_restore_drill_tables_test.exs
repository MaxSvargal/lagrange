defmodule Lagrange.Hosting.HostRestoreDrillTablesTest do
  @moduledoc """
  `deployment/FR-042`: the restore drill compares permanent tables, because a physical restore
  empties every unlogged one. Runs the drill's own query on a real server.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestRepo

  @drill Path.join(LagrangeHost.package_roles(), "backups/templates/product-restore-drill.j2")

  defp tables_query do
    [query] =
      Regex.run(~r/^def tables\(.*\n.*, db, "(.+)"\)\]$/m, File.read!(@drill),
        capture: :all_but_first
      )

    query
  end

  defp listed(prefix) do
    TestRepo.query!(tables_query()).rows
    |> List.flatten()
    |> Enum.filter(&String.contains?(&1, prefix))
  end

  @tag subject: "LagrangeHost/restore-drill-permanent-tables"
  test "the drill's table list keeps permanent tables and leaves out unlogged and temporary ones" do
    for statement <- [
          "CREATE SCHEMA drill_scope",
          "CREATE TABLE drill_scope.kept (id int)",
          ~s|CREATE TABLE drill_scope."Kept Too" (id int)|,
          "CREATE TABLE drill_scope.parted (id int) PARTITION BY RANGE (id)",
          "CREATE UNLOGGED TABLE drill_scope.emptied (id int)",
          "CREATE TEMPORARY TABLE drill_scope_temporary (id int)"
        ] do
      TestRepo.query!(statement)
    end

    assert Enum.sort(listed("drill_scope")) ==
             Enum.sort(["drill_scope.kept", "drill_scope.parted", ~s|drill_scope."Kept Too"|])
  end
end
