defmodule Lagrange.Promoted.ResumeSuspendedJobsAndCheckQueues.ResumeSuspendedJobsTest do
  @moduledoc """
  Promoted out of the archived change resume-suspended-jobs-and-check-queues.

  `tenancy/FR-019/S4` -- a job a suspension cancelled runs once after the
  resume.
  `tenancy/FR-019/S5` -- an offboarded tenant's cancelled job is never run.
  """
  use Lagrange.Platform.DataCase, async: true

  import Ecto.Query

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.NoteWriter
  alias Lagrange.Platform.TestSupport.Notes
  alias Lagrange.Scope
  alias Lagrange.Tenancy

  setup do
    {tenant, _scope} = Generators.Tenancy.tenant_with_scope()
    %{admin: Generators.Accounts.platform_admin(), tenant: tenant}
  end

  @tag scenario: "tenancy/FR-019/S4"
  test "a job cancelled by a suspension runs once after the resume", ctx do
    {:ok, tenant} = Tenancy.suspend_tenant(ctx.tenant, "unpaid", actor: ctx.admin)
    job = insert_note!(tenant, "started")

    drain(:tenant_work)
    assert state(job) == "cancelled"

    {:ok, tenant} = Tenancy.resume_tenant(tenant, actor: ctx.admin)
    drain(:tenancy_reconcile)
    drain(:tenant_work)
    assert state(job) == "completed"

    {:ok, tenant} = Tenancy.suspend_tenant(tenant, "unpaid again", actor: ctx.admin)
    {:ok, tenant} = Tenancy.resume_tenant(tenant, actor: ctx.admin)
    drain(:tenancy_reconcile)
    drain(:tenant_work)

    assert bodies(tenant) == ["started"]
  end

  @tag scenario: "tenancy/FR-019/S5"
  test "an offboarded tenant's cancelled job is never run", ctx do
    {:ok, tenant} = Tenancy.suspend_tenant(ctx.tenant, "unpaid", actor: ctx.admin)
    job = insert_note!(tenant, "lost")
    drain(:tenant_work)

    {:ok, _tenant} = Tenancy.offboard_tenant(tenant, actor: ctx.admin)

    resume = Oban.insert!(Tenancy.Workers.ResumeSuspendedJobs.job(tenant.id, nil))
    drain(:tenancy_reconcile)
    drain(:tenant_work)

    assert state(resume) == "cancelled"
    assert state(job) == "cancelled"
  end

  defp insert_note!(tenant, body),
    do: Oban.insert!(NoteWriter.new(%{"tenant_id" => tenant.id, "body" => body}))

  defp drain(queue), do: Oban.drain_queue(queue: queue, with_safety: false, with_scheduled: true)

  defp state(job), do: Repo.one!(from(j in Oban.Job, where: j.id == ^job.id, select: j.state))

  defp bodies(tenant) do
    {:ok, scope} = Scope.for_tenant(tenant)
    {:ok, notes} = Notes.list_notes(scope: scope)
    Enum.map(notes, & &1.body)
  end
end
