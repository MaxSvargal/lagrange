defmodule Lagrange.Platform.Test.SettleScopeTest do
  @moduledoc "`Lagrange.Platform.Test.settle/1` and a FairEngine drain from a test see only the calling test's jobs; settle reports an owner-less job and leaves one another test holds (`testing/FR-076`)."
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "commits Oban jobs every sandboxed test would see"

  import ExUnit.CaptureIO

  alias Ecto.Adapters.SQL.Sandbox
  alias Lagrange.Platform.Test.CommittedJob
  alias Lagrange.Platform.Test.SettleTest.Hop
  alias Lagrange.Platform.Test.SettleTest.Loop

  @tenant "drain-scope-tenant"

  defp args(extra \\ %{}) do
    reply = self() |> :erlang.term_to_binary() |> Base.encode64()
    Map.merge(%{"hops" => 0, "reply" => reply}, extra)
  end

  @tag subject: "Lagrange.Platform.Test.settle/foreign-job-not-counted"
  test "testing/FR-076/S4: another test's committed job is neither run nor counted" do
    foreign = CommittedJob.commit(Hop, :effects, %{"lagrange_owner" => "<0.1.0>"}, args())
    {:ok, own} = Oban.insert(Hop.new(args()))

    assert :ok = Lagrange.Platform.Test.settle(deadline_ms: 0)
    assert Repo.reload!(own).state == "completed"
    assert Repo.get!(Oban.Job, foreign).state == "available"
  end

  @tag subject: "Lagrange.Platform.Test.settle/unattributed-job-reported"
  test "testing/FR-076/S7: an owner-less committed job is reported, not failed" do
    id = CommittedJob.commit(Hop, :effects, %{}, args())

    output = capture_io(fn -> assert :ok = Lagrange.Platform.Test.settle() end)

    assert output =~ "unattributed job: effects #{inspect(Hop)} #{id}"
    assert Repo.get!(Oban.Job, id).state == "available"
  end

  @tag subject: "Lagrange.Platform.Test.settle/job-that-never-finishes"
  test "testing/FR-076/S3: a job that never finishes is named" do
    {:ok, _} = Oban.insert(Loop.new(%{}))

    assert_raise RuntimeError, ~r/:effects \(#{inspect(Loop)}\)/, fn ->
      Lagrange.Platform.Test.settle(deadline_ms: 200)
    end
  end

  describe "settle/1 beside a held job" do
    setup do
      held =
        Sandbox.unboxed_run(Repo, fn -> Oban.insert!(Hop.new(%{"hops" => 0, "reply" => ""})) end)

      on_exit(fn ->
        Sandbox.unboxed_run(Repo, fn -> Repo.delete_all(where(Oban.Job, id: ^held.id)) end)
      end)

      test = self()

      holder =
        spawn_link(fn ->
          :ok = Sandbox.checkout(Repo)
          Repo.query!("SELECT id FROM oban_jobs WHERE id = $1 FOR UPDATE", [held.id])
          send(test, :held)

          receive do
            :release -> :ok
          end
        end)

      assert_receive :held
      on_exit(fn -> send(holder, :release) end)
      %{held: held}
    end

    @tag subject: "Lagrange.Platform.Test.settle/held-job-left"
    test "a job another transaction holds is neither run nor named past the deadline", %{
      held: held
    } do
      {:ok, _} = Oban.insert(Hop.new(args()))

      assert :ok = Lagrange.Platform.Test.settle(deadline_ms: 0)
      assert_received :settled
      assert Repo.reload!(held).state == "available"
    end
  end

  describe "a FairEngine drain" do
    defp conf, do: Oban.Config.new(repo: Repo, engine: Lagrange.Tenancy.FairEngine)

    defp commit_foreign do
      args = args(%{"tenant_id" => @tenant})
      %{id: CommittedJob.commit(Hop, :effects, %{"lagrange_owner" => "<0.1.0>"}, args)}
    end

    @tag subject: "Lagrange.Tenancy.FairEngine.fetch_jobs/3/drain-scoped-to-owner"
    test "testing/FR-076/S4: another test's committed job is neither run nor counted" do
      foreign = commit_foreign()
      {:ok, own} = Oban.insert(Hop.new(args(%{"tenant_id" => @tenant})))

      assert %{success: 1} = Oban.drain_queue(queue: :effects)
      assert Repo.reload!(own).state == "completed"
      assert Repo.get!(Oban.Job, foreign.id).state == "available"
    end

    @tag subject: "Lagrange.Tenancy.FairEngine.fetch_jobs/3/outside-a-drain-unscoped"
    test "testing/FR-076/S6: a fetch outside a drain is the production query" do
      foreign = commit_foreign()
      meta = %{queue: "effects", limit: 10, paused: false, node: "n", uuid: "u"}

      {:error, ids} =
        Repo.transaction(fn ->
          {:ok, {_meta, jobs}} = Oban.Engine.fetch_jobs(conf(), meta, %{})
          Repo.rollback(Enum.map(jobs, & &1.id))
        end)

      assert foreign.id in ids
    end
  end
end
