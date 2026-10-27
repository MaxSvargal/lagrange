defmodule Lagrange.Tenancy.SuspensionReachTest do
  @moduledoc """
  Suspension must **reach** work already in flight, not merely refuse the next
  request (002 T043, T063, FR-005b, quickstart Scenario 3).

  Per [research.md](research.md) R6 this is the plan's highest-risk item, because
  implementing the action-time policy check alone passes a fresh-request test
  while leaving open connections and queued jobs serving a suspended tenant's
  data. All three paths are asserted here:

    1. a fresh request is refused,
    2. a job enqueued while `active` does not proceed once suspended,
    3. an open connection stops serving.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- suspension reaches fresh requests, queued jobs and open processes
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Scope
  alias Lagrange.Tenancy
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.NoteWriter
  alias Lagrange.Platform.TestSupport.Notes
  alias Lagrange.Platform.TestSupport.SystemNoteWriter

  setup do
    %{admin: Generators.Accounts.platform_admin()}
  end

  describe "path 1: fresh requests (FR-005b)" do
    @tag subject: "Lagrange.Tenancy/new-scope-built-suspended-tenant"
    test "a new scope cannot be built for a suspended tenant", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "non-payment", actor: admin)

      assert {:error, :tenant_suspended} = Scope.for_tenant(tenant)
    end
  end

  describe "path 2: queued work (FR-005b)" do
    @tag subject: "Lagrange.Tenancy/job-enqueued-while-active-proceed"
    test "a job enqueued while active does not proceed after suspension", %{admin: admin} do
      {tenant, scope} = Generators.Tenancy.tenant_with_scope()

      # Enqueued while the tenant is legitimately active.
      {:ok, job} =
        %{"tenant_id" => tenant.id, "body" => "queued-before-suspension"}
        |> NoteWriter.new()
        |> Oban.insert()

      assert job.state == "available"

      # Suspension happens between enqueue and execution.
      {:ok, suspended} = Tenancy.suspend_tenant(tenant, "suspended mid-queue", actor: admin)

      # The job must refuse rather than run: scope is rebuilt at execution time,
      # so it sees the *current* state, not the state at enqueue time.
      assert {:cancel, :tenant_suspended} =
               perform_job(NoteWriter, %{
                 "tenant_id" => tenant.id,
                 "body" => "queued-before-suspension"
               })

      # And nothing was written.
      {:ok, resumed} = Tenancy.resume_tenant(suspended, actor: admin)
      {:ok, refreshed_scope} = Scope.for_tenant(resumed)
      assert {:ok, []} = Notes.list_notes(scope: refreshed_scope)
      assert scope
    end

    @tag subject: "Lagrange.Tenancy/work-resumes-normally-once-tenant"
    test "work resumes normally once the tenant is resumed", %{admin: admin} do
      {tenant, _scope} = Generators.Tenancy.tenant_with_scope()

      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "temporary", actor: admin)

      assert {:cancel, :tenant_suspended} =
               perform_job(NoteWriter, %{"tenant_id" => tenant.id, "body" => "blocked"})

      {:ok, tenant} = Tenancy.resume_tenant(tenant, actor: admin)

      assert {:ok, _} =
               perform_job(NoteWriter, %{"tenant_id" => tenant.id, "body" => "allowed"})

      {:ok, scope} = Scope.for_tenant(tenant)
      {:ok, notes} = Notes.list_notes(scope: scope)
      assert Enum.map(notes, & &1.body) == ["allowed"]
    end

    @tag subject: "Lagrange.Tenancy/offboarding-tenant-queued-work-proceed"
    test "an offboarding tenant's queued work does not proceed either", %{admin: admin} do
      {tenant, _scope} = Generators.Tenancy.tenant_with_scope()
      {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)

      assert {:cancel, :tenant_offboarding} =
               perform_job(NoteWriter, %{"tenant_id" => tenant.id, "body" => "doomed"})
    end
  end

  describe "system-mode jobs (tenancy/FR-019)" do
    @tag subject: "tenancy/FR-019/S2"
    test "a system-mode job still runs for a suspended tenant", %{admin: admin} do
      {tenant, _scope} = Generators.Tenancy.tenant_with_scope()
      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "unpaid", actor: admin)

      assert {:ok, _id} =
               perform_job(SystemNoteWriter, %{"tenant_id" => tenant.id, "body" => "kept"})

      {:ok, tenant} = Tenancy.resume_tenant(tenant, actor: admin)
      {:ok, scope} = Scope.for_tenant(tenant)
      {:ok, notes} = Notes.list_notes(scope: scope)
      assert Enum.map(notes, & &1.body) == ["kept"]
    end

    @tag subject: "tenancy/FR-019/S3"
    test "a system-mode job for a missing or offboarding tenant is cancelled", %{admin: admin} do
      assert {:cancel, :tenant_not_found} =
               perform_job(SystemNoteWriter, %{
                 "tenant_id" => Ash.UUID.generate(),
                 "body" => "lost"
               })

      {tenant, _scope} = Generators.Tenancy.tenant_with_scope()
      {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)

      assert {:cancel, :tenant_offboarding} =
               perform_job(SystemNoteWriter, %{"tenant_id" => tenant.id, "body" => "doomed"})
    end
  end

  describe "path 3: state change is broadcast (FR-005b, research R6)" do
    @tag subject: "Lagrange.Tenancy/suspending-broadcasts-tenant-topic"
    test "suspending broadcasts on the tenant's topic", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      Phoenix.PubSub.subscribe(Lagrange.Platform.PubSub, Tenancy.topic(tenant.id))

      {:ok, _} = Tenancy.suspend_tenant(tenant, "reason", actor: admin)

      # This broadcast is what lets an *already connected* session learn about
      # the suspension. Without it, only the next request would notice.
      assert_receive {:tenant_state_changed, tenant_id, :suspended}
      assert tenant_id == tenant.id
    end

    @tag subject: "Lagrange.Tenancy/offboarding-resuming-also-broadcast"
    test "offboarding and resuming also broadcast", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      Phoenix.PubSub.subscribe(Lagrange.Platform.PubSub, Tenancy.topic(tenant.id))

      {:ok, tenant} = Tenancy.suspend_tenant(tenant, "reason", actor: admin)
      assert_receive {:tenant_state_changed, _, :suspended}

      {:ok, tenant} = Tenancy.resume_tenant(tenant, actor: admin)
      assert_receive {:tenant_state_changed, _, :active}

      {:ok, _} = Tenancy.offboard_tenant(tenant, actor: admin)
      assert_receive {:tenant_state_changed, _, :offboarding}
    end

    @tag subject: "Lagrange.Tenancy/long-lived-process-holding-scope"
    test "a long-lived process holding a scope stops serving on receipt", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, scope} = Scope.for_tenant(tenant, actor: admin)
      test_pid = self()

      # Stands in for any process that mounted while active and then kept
      # serving: a LiveView, a channel, a streaming request. The requirement is
      # that it *stops*, so the assertion is that it dies -- asserting only that
      # a message arrived would be satisfied by a subscriber that ignored it.
      session =
        spawn_link(fn ->
          Phoenix.PubSub.subscribe(Lagrange.Platform.PubSub, Tenancy.topic(tenant.id))
          send(test_pid, :subscribed)

          receive do
            {:tenant_state_changed, _id, state} when state != :active ->
              send(test_pid, {:stopped_serving, state})
              exit(:normal)
          end
        end)

      assert_receive :subscribed
      ref = Process.monitor(session)

      # It could still serve at this moment -- that is what makes the next step
      # meaningful rather than vacuous.
      assert Notes.list_notes!(scope: scope) == []

      {:ok, _} = Tenancy.suspend_tenant(tenant, "reason", actor: admin)

      assert_receive {:stopped_serving, :suspended}
      assert_receive {:DOWN, ^ref, :process, ^session, :normal}

      # And the scope it was holding is now dead too: a rebuild is refused, so
      # the session cannot simply reconnect with what it had.
      assert {:error, :tenant_suspended} = Scope.for_tenant(tenant, actor: admin)
    end
  end
end
