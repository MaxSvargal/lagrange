defmodule Lagrange.Tenancy.FairEngineDrainScopeTest do
  @moduledoc "A drain from a test fetches only that test's jobs; any other fetch is the production query (`testing/FR-076`)."
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "commits an Oban job every sandboxed test would see"

  alias Ecto.Adapters.SQL.Sandbox
  alias Lagrange.Platform.Test.SettleTest.Hop

  @tenant "drain-scope-tenant"

  defp conf, do: Oban.Config.new(repo: Repo, engine: Lagrange.Tenancy.FairEngine)

  defp args(extra \\ %{}) do
    reply = self() |> :erlang.term_to_binary() |> Base.encode64()
    Map.merge(%{"hops" => 0, "reply" => reply, "tenant_id" => @tenant}, extra)
  end

  defp commit_foreign(meta) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {1, [%{id: id}]} =
      Sandbox.unboxed_run(Repo, fn ->
        Repo.insert_all(
          "oban_jobs",
          [
            %{
              state: "available",
              queue: "effects",
              worker: inspect(Hop),
              args: args(),
              priority: 0,
              inserted_at: now,
              scheduled_at: now,
              errors: [],
              tags: [],
              meta: meta
            }
          ],
          returning: [:id]
        )
      end)

    job = %{id: id}

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn -> Repo.delete_all(where(Oban.Job, id: ^job.id)) end)
    end)

    job
  end

  @tag subject: "Lagrange.Tenancy.FairEngine.fetch_jobs/3/drain-scoped-to-owner"
  test "testing/FR-076/S4: another test's committed job is neither run nor counted" do
    foreign = commit_foreign(%{"lagrange_owner" => "<0.1.0>"})
    {:ok, own} = Oban.insert(Hop.new(args()))

    assert %{success: 1} = Oban.drain_queue(queue: :effects)
    assert Repo.reload!(own).state == "completed"
    assert Repo.get!(Oban.Job, foreign.id).state == "available"
  end

  @tag subject: "Lagrange.Tenancy.FairEngine.fetch_jobs/3/outside-a-drain-unscoped"
  test "testing/FR-076/S6: a fetch outside a drain is the production query" do
    foreign = commit_foreign(%{"lagrange_owner" => "<0.1.0>"})
    queue = "effects"

    meta = %{queue: queue, limit: 10, paused: false, node: "n", uuid: "u"}

    {:error, ids} =
      Repo.transaction(fn ->
        {:ok, {_meta, jobs}} = Oban.Engine.fetch_jobs(conf(), meta, %{})
        Repo.rollback(Enum.map(jobs, & &1.id))
      end)

    assert foreign.id in ids
  end
end
