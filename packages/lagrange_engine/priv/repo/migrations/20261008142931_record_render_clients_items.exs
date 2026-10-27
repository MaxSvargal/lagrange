defmodule Lagrange.Repo.Migrations.RecordRenderClientsItems do
  @moduledoc """
  Adds a run's render, clients and items, backfilled for every briefed run
  from its blueprint slug.
  """

  use Ecto.Migration

  @slugs %{
    "blank" => %{render: "plain", items: []},
    "site" => %{render: "plain", items: []},
    "landing" => %{render: "plain", items: ["contact"]},
    "app" => %{render: "live", items: []},
    "store" => %{render: "live", items: ["owner_area", "cart", "payments"]},
    "store_v1" => %{render: "live", items: ["owner_area", "cart", "payments"]}
  }

  def up do
    alter table(:agent_runs) do
      add :render, :text
      add :clients, {:array, :text}, null: false, default: ["web"]
      add :items, {:array, :text}, null: false, default: []
    end

    flush()

    execute("""
    UPDATE agent_runs
    SET render = CASE blueprint_slug #{cases(:render)} ELSE 'plain' END,
        items = CASE blueprint_slug #{cases(:items)} ELSE ARRAY[]::text[] END
    WHERE briefed_at IS NOT NULL
    """)
  end

  def down do
    alter table(:agent_runs) do
      remove :items
      remove :clients
      remove :render
    end
  end

  defp cases(field) do
    Enum.map_join(@slugs, " ", fn {slug, mapped} ->
      "WHEN #{literal(slug)} THEN #{value(Map.fetch!(mapped, field))}"
    end)
  end

  defp value(items) when is_list(items),
    do: "ARRAY[" <> Enum.map_join(items, ", ", &literal/1) <> "]::text[]"

  defp value(render), do: literal(render)

  defp literal(text), do: "'" <> String.replace(text, "'", "''") <> "'"
end
