defmodule Lagrange.Repo.Migrations.StopSharingDesignsToTheGallery do
  @moduledoc """
  A template is the platform's alone (`design/FR-215`,
  `stop-sharing-designs-to-the-gallery` D1, D4).

  Every contribution is retired, not deleted: a person who opened one keeps
  what they started, and `tenant_id` stays as its provenance. The reads return
  no row with a `tenant_id`, so a row this missed is hidden anyway. Queued
  contribution jobs are deleted, since their worker no longer exists. Then the
  curation, auto-publish and sharing columns and the settings table go.

  Generated with `mix ash_postgres.generate_migrations`; the two statements
  before the drops and the settings table's drop are by hand. `down` puts the
  columns and the table back empty: what curation recorded is not restored.
  """

  use Ecto.Migration

  def up do
    execute("DELETE FROM oban_jobs WHERE worker = 'Axonn.Workers.ContributionWorker'")

    alter table(:tenants) do
      remove :share_designs_to_gallery?
      remove :gallery_sharing_changed_by_user_id
      remove :gallery_sharing_changed_at
    end
  end

  def down do
    alter table(:tenants) do
      add :gallery_sharing_changed_at, :utc_datetime_usec
      add :gallery_sharing_changed_by_user_id, :uuid
      add :share_designs_to_gallery?, :boolean, null: false, default: true
    end
  end
end
