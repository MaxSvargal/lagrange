defmodule Lagrange.Engine.SettleScopeTest do
  @moduledoc "`testing/FR-076`: a settle stages only the calling test's scheduled jobs."
  use Lagrange.Engine.Test.Case,
    async: false,
    reason: "commits a scheduled job every sandboxed test would see"

  alias Ecto.Adapters.SQL.Sandbox
  alias Lagrange.Engine.Test.EchoPipeline
  alias Lagrange.Engine.Workers.StageWorker

  defp commit_scheduled(meta) do
    conf = Oban.config()

    {1, [%{id: id}]} =
      Sandbox.unboxed_run(conf.repo, fn ->
        Oban.Repo.insert_all(
          conf,
          "oban_jobs",
          [
            %{
              state: "scheduled",
              queue: "stages",
              worker: inspect(StageWorker),
              args: %{"run_id" => Ecto.UUID.generate()},
              priority: 0,
              inserted_at: ~N[2000-01-01 00:00:00],
              scheduled_at: ~N[2000-01-01 00:00:00],
              errors: [],
              tags: [],
              meta: meta
            }
          ],
          returning: [:id]
        )
      end)

    on_exit(fn ->
      Sandbox.unboxed_run(conf.repo, fn ->
        Oban.Repo.query!(conf, "DELETE FROM oban_jobs WHERE id = $1", [id])
      end)
    end)

    id
  end

  @tag subject: "testing/FR-076/S5-another-tests-scheduled-job-is-not-staged"
  test "testing/FR-076/S5: another test's scheduled job is not staged", %{scope: scope} do
    foreign = commit_scheduled(%{"lagrange_owner" => "<0.1.0>"})
    admitted = admit(EchoPipeline, "say it", scope: scope, from: :say)

    assert settle(admitted.run.id, scope).stop == :ended
    assert Oban.Repo.get(Oban.config(), Oban.Job, foreign).state == "scheduled"
  end
end
