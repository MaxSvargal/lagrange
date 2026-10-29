defmodule Lagrange.Outbox.RunUnderTheOldWorkerNameTest do
  @moduledoc """
  `platform/FR-021` -- a job an older node enqueues under
  `Lagrange.Effects.Workers.RunEffect` during a rolling upgrade still runs
  its effect to done.
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Outbox.Run
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Resource.Effects

  @tag subject: "platform/FR-021/a-job-under-the-old-worker"
  test "a job stored under the old worker name runs the effect and its run reaches done" do
    parent = self()

    Effects.bind(:send_invitation, fn _payload, _context ->
      send(parent, :ran)
      :ok
    end)

    tenant = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    email = "old-worker-#{System.unique_integer([:positive])}@example.test"
    invitation = Lagrange.Accounts.invite!(email, tenant.id, %{}, actor: inviter)

    [run] =
      Run
      |> Ash.Query.filter(effect == "send_invitation" and key == ^invitation.id)
      |> Ash.read!(authorize?: false)

    TestRepo.query!("DELETE FROM oban_jobs WHERE args->>'run_id' = $1", [run.id])

    %{"run_id" => run.id, "tenant_id" => run.tenant_id}
    |> Lagrange.Effects.Workers.RunEffect.new()
    |> Oban.insert!()

    assert %{success: 1, failure: 0} = Oban.drain_queue(queue: :effects, with_safety: false)
    assert_received :ran
    assert Ash.get!(Run, run.id, authorize?: false).state == :done
  end
end
