defmodule Lagrange.Tenancy.FairFetchIndexTest do
  @moduledoc """
  `tenancy/FR-020`: the fair fetch's scan probes `oban_jobs_fair_fetch`.
  """
  use Lagrange.Platform.DataCase, async: true

  @tag subject: "Lagrange.Tenancy.FairEngine.fetch_jobs/3"
  test "the migrated database holds the partial fetch-order index over available jobs" do
    %{rows: rows} =
      Repo.query!(
        "select indexdef from pg_indexes where tablename = 'oban_jobs' and indexname = 'oban_jobs_fair_fetch'"
      )

    assert [[definition]] = rows
    assert definition =~ "WHERE (state = 'available'"
    assert definition =~ "priority, scheduled_at, id"
  end
end
