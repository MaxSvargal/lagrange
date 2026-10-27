defmodule Lagrange.Promoted.ReduceHotPathDatabaseWork.FairFetchTest do
  @moduledoc """
  Promoted out of the archived change reduce-hot-path-database-work.

  `tenancy/FR-020/S1`–`S2`: a fair fetch ranks each tenant's first
  `demand` jobs, and keeps the order a full ranking would give.
  """
  use Lagrange.Platform.DataCase, async: true

  defp conf, do: Oban.Config.new(repo: Repo, engine: Lagrange.Tenancy.FairEngine)

  defp insert(queue, tenant, count, priority \\ 0) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    rows =
      for _ <- 1..count do
        %{
          state: "available",
          queue: queue,
          worker: "Probe",
          args: %{"tenant_id" => tenant},
          priority: priority,
          inserted_at: now,
          scheduled_at: now,
          attempted_by: nil,
          errors: [],
          tags: [],
          meta: %{}
        }
      end

    Repo.insert_all("oban_jobs", rows)
  end

  defp fetch(queue, demand) do
    meta = %{
      queue: queue,
      limit: demand,
      paused: false,
      node: "contract",
      uuid: Ecto.UUID.generate()
    }

    {:ok, {_meta, jobs}} = Oban.Engine.fetch_jobs(conf(), meta, %{})
    jobs
  end

  setup do
    %{queue: "fair_fetch_#{System.unique_integer([:positive])}"}
  end

  describe "tenancy/FR-020/S1" do
    @describetag scenario: "tenancy/FR-020/S1"

    test "a deep backlog does not hold another tenant back", %{queue: queue} do
      insert(queue, "deep", 50)
      insert(queue, "shallow", 1)

      jobs = fetch(queue, 2)

      assert jobs |> Enum.map(& &1.args["tenant_id"]) |> Enum.sort() == ["deep", "shallow"]
    end
  end

  describe "tenancy/FR-020/S2" do
    @describetag scenario: "tenancy/FR-020/S2"

    test "within a tenant, priority still orders the jobs", %{queue: queue} do
      insert(queue, "one", 3, 3)
      insert(queue, "one", 1, 0)

      assert [%{priority: 0}] = fetch(queue, 1)
    end
  end
end
