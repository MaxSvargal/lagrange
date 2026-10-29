defmodule Lagrange.Platform.FirstRunSchemaTest do
  @moduledoc """
  A database migrated from empty through every package layer holds each
  registered resource's table and columns (`platform/FR-072`).
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestRepo

  @tag subject: "Lagrange.Platform.Migrations/first-run-holds-every-resource-table"
  test "every registered resource's table and columns exist after a first run" do
    missing =
      for domain <- Lagrange.Config.ash_domains(),
          resource <- Ash.Domain.Info.resources(domain),
          Ash.Resource.Info.data_layer(resource) == AshPostgres.DataLayer,
          AshPostgres.DataLayer.Info.migrate?(resource),
          table = AshPostgres.DataLayer.Info.table(resource),
          table != nil,
          columns = columns(table),
          attribute <- Ash.Resource.Info.attributes(resource),
          to_string(attribute.source) not in columns,
          do: {table, attribute.source}

    assert missing == [], "first-run schema lacks: #{inspect(Enum.uniq(missing))}"
  end

  defp columns(table) do
    %{rows: rows} =
      TestRepo.query!(
        "SELECT column_name FROM information_schema.columns " <>
          "WHERE table_schema = 'public' AND table_name = $1",
        [table]
      )

    List.flatten(rows)
  end
end
