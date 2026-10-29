defmodule Lagrange.Tenancy.ResumeSuspendedJobsTest do
  @moduledoc "Which cancelled jobs `Lagrange.Tenancy.Workers.ResumeSuspendedJobs` retries (`tenancy/FR-019`)."
  use Lagrange.Platform.DataCase, async: true

  import Ecto.Query

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.NoteWriter
  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Workers.ResumeSuspendedJobs

  defmodule PerKey do
    @moduledoc false
    use Lagrange.Tenancy.Workers.TenantWorker,
      queue: :tenant_work,
      unique: [keys: [:tenant_id, :key], period: :infinity]

    @impl true
    def perform_scoped(_job, _scope), do: :ok
  end

  defmodule Sweep do
    @moduledoc false
    use Lagrange.Tenancy.Workers.TenantWorker, queue: :tenant_work, resume: false

    @impl true
    def perform_scoped(_job, _scope), do: :ok
  end

  setup do
    {tenant, _scope} = Generators.Tenancy.tenant_with_scope()
    admin = Generators.Accounts.platform_admin()
    {:ok, tenant} = Tenancy.suspend_tenant(tenant, "unpaid", actor: admin)
    %{admin: admin, tenant: tenant}
  end

  @tag subject: "tenancy/FR-019/jobs-told-apart-by-unique-keys"
  test "jobs its worker's unique keys call the same are retried once", %{tenant: tenant} do
    first = Oban.insert!(PerKey.new(%{"tenant_id" => tenant.id, "key" => "a", "n" => 1}))
    second = insert_unchecked!(PerKey.new(%{"tenant_id" => tenant.id, "key" => "a", "n" => 2}))
    other = Oban.insert!(PerKey.new(%{"tenant_id" => tenant.id, "key" => "b", "n" => 1}))
    drain(:tenant_work)

    sweep(tenant, nil)

    assert Enum.map([first, second, other], &state/1) == ["cancelled", "available", "available"]
  end

  @tag subject: "tenancy/FR-019/a-worker-taking-resume-false-stays-cancelled"
  test "a worker taking resume: false stays cancelled", %{tenant: tenant} do
    job = Oban.insert!(Sweep.new(%{"tenant_id" => tenant.id}))
    drain(:tenant_work)

    sweep(tenant, nil)

    assert state(job) == "cancelled"
  end

  @tag subject: "tenancy/FR-019/a-job-cancelled-before-the-suspension-stays"
  test "a job cancelled before the suspension began stays cancelled", %{tenant: tenant} do
    old = Oban.insert!(NoteWriter.new(%{"tenant_id" => tenant.id, "body" => "old"}))
    new = Oban.insert!(NoteWriter.new(%{"tenant_id" => tenant.id, "body" => "new"}))
    since = DateTime.add(DateTime.utc_now(), -5)
    drain(:tenant_work)

    Repo.update_all(where(Oban.Job, [j], j.id == ^old.id),
      set: [cancelled_at: DateTime.add(since, -60)]
    )

    sweep(tenant, since)

    assert Enum.map([old, new], &state/1) == ["cancelled", "available"]
  end

  defp sweep(tenant, since) do
    {:ok, _tenant} = Tenancy.resume_tenant(tenant, actor: Generators.Accounts.platform_admin())
    Repo.delete_all(where(Oban.Job, [j], j.queue == "tenancy_reconcile"))
    Oban.insert!(ResumeSuspendedJobs.job(tenant.id, since))
    Oban.drain_queue(queue: :tenancy_reconcile, with_safety: false, with_scheduled: true)
  end

  defp insert_unchecked!(changeset),
    do: Oban.insert!(Ecto.Changeset.delete_change(changeset, :unique))

  defp drain(queue), do: Oban.drain_queue(queue: queue, with_safety: false)

  defp state(job), do: Repo.one!(from(j in Oban.Job, where: j.id == ^job.id, select: j.state))
end
