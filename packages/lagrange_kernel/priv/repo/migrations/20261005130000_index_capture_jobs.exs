defmodule Lagrange.Repo.Migrations.IndexCaptureJobs do
  @moduledoc """
  `Axonn.Design.StageJobs.for_capture/2` reads a capture's jobs from
  `oban_jobs` by `args->>'capture_id'` or `args->>'page_id'` on every tick of
  every open capture page. With captures running side by side
  (`design/FR-269`) that was a scan of the whole queue; these partial indexes
  cover the capture queue alone.

  `oban_jobs` belongs to Oban, so these live outside any resource snapshot,
  as `20260901083519_add_review_read_path_indexes` does.
  """
  use Ecto.Migration

  def up do
    create_if_not_exists index(:oban_jobs, ["(args->>'capture_id')"],
                           name: "oban_jobs_template_capture_capture_id",
                           where: "queue = 'template_capture'"
                         )

    create_if_not_exists index(:oban_jobs, ["(args->>'page_id')"],
                           name: "oban_jobs_template_capture_page_id",
                           where: "queue = 'template_capture'"
                         )
  end

  def down do
    drop_if_exists index(:oban_jobs, ["(args->>'page_id')"],
                     name: "oban_jobs_template_capture_page_id"
                   )

    drop_if_exists index(:oban_jobs, ["(args->>'capture_id')"],
                     name: "oban_jobs_template_capture_capture_id"
                   )
  end
end
