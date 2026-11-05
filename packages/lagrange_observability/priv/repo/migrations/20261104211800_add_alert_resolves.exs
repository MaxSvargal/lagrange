defmodule Lagrange.Repo.Migrations.AddAlertResolves do
  @moduledoc """
  Adds how an alert resolves (`observability/FR-012`). Existing rows resolve
  on their condition, except the `site.back:` notices.
  """

  use Ecto.Migration

  def up do
    alter table(:observability_alerts) do
      add(:resolves, :text)
    end

    execute("""
    UPDATE observability_alerts
    SET resolves = CASE WHEN rule LIKE 'site.back:%' THEN 'notice' ELSE 'condition' END
    """)

    alter table(:observability_alerts) do
      modify(:resolves, :text, null: false)
    end
  end

  def down do
    alter table(:observability_alerts) do
      remove(:resolves)
    end
  end
end
