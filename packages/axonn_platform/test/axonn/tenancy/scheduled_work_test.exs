defmodule Axonn.Tenancy.ScheduledWorkTest do
  @moduledoc """
  All-tenant scheduled work enqueues one job per tenant, and two tenants' contexts
  are never active within a single job.
  """
  use Axonn.Platform.DataCase, async: true
  # guards: agents-runs requirement: convergence is enqueued one tenant at a time
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Platform.TestSupport.NoteWriter
  alias Axonn.Platform.TestSupport.Notes
  alias Axonn.Tenancy.Workers.AllTenantsWorker

  describe "fan-out shape (FR-023)" do
    @tag subject: "Axonn.Tenancy.Workers.AllTenantsWorker/enqueues-exactly-one-job-per"
    test "enqueues exactly one job per active tenant" do
      {a, _} = Generators.Tenancy.tenant_with_scope()
      {b, _} = Generators.Tenancy.tenant_with_scope()
      {c, _} = Generators.Tenancy.tenant_with_scope()

      assert :ok =
               perform_job(AllTenantsWorker, %{
                 "worker" => to_string(NoteWriter),
                 "args" => %{"body" => "scheduled"}
               })

      enqueued = all_enqueued(worker: NoteWriter)
      tenant_ids = Enum.map(enqueued, & &1.args["tenant_id"]) |> Enum.sort()

      assert length(enqueued) == 3
      assert tenant_ids == Enum.sort([a.id, b.id, c.id])

      # One tenant per job -- never a job carrying a list of tenants.
      assert Enum.all?(enqueued, fn job ->
               is_binary(job.args["tenant_id"])
             end)
    end

    @tag subject: "Axonn.Tenancy.Workers.AllTenantsWorker/suspended-tenant-receives-scheduled-job"
    test "a suspended tenant receives no scheduled job" do
      admin = Generators.Accounts.platform_admin()
      {active, _} = Generators.Tenancy.tenant_with_scope()
      {suspended, _} = Generators.Tenancy.tenant_with_scope()

      {:ok, _} = Axonn.Tenancy.suspend_tenant(suspended, "paused", actor: admin)

      assert :ok =
               perform_job(AllTenantsWorker, %{
                 "worker" => to_string(NoteWriter),
                 "args" => %{"body" => "scheduled"}
               })

      tenant_ids = all_enqueued(worker: NoteWriter) |> Enum.map(& &1.args["tenant_id"])

      assert tenant_ids == [active.id]
      refute suspended.id in tenant_ids
    end

    @tag subject: "Axonn.Tenancy.Workers.AllTenantsWorker/fanned-job-writes-tenant-store"
    test "each fanned-out job writes only into its own tenant's store" do
      {a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {b, scope_b} = Generators.Tenancy.tenant_with_scope()

      assert :ok =
               perform_job(AllTenantsWorker, %{
                 "worker" => to_string(NoteWriter),
                 "args" => %{"body" => "fanned"}
               })

      Enum.each(all_enqueued(worker: NoteWriter), fn job ->
        assert {:ok, _} = perform_job(NoteWriter, job.args)
      end)

      {:ok, a_notes} = Notes.list_notes(scope: scope_a)
      {:ok, b_notes} = Notes.list_notes(scope: scope_b)

      assert length(a_notes) == 1
      assert length(b_notes) == 1
      assert a.id != b.id
    end
  end
end
