defmodule Lagrange.Outbox.DurableSignalTest do
  @moduledoc """
  `platform/FR-121`: a listener delivered by `AshOban.Signals` is enqueued
  in the emitting transaction and runs after the commit with the emitter's
  tenant and person, and `Lagrange.Outbox.Listener` makes it take effect
  once per signal. A posting that emits `:document_posted` stands in for
  any emitter, and the ledger's `:recalculate` for any durable listener.
  The job is captured with `Oban.Testing`, as `platform/FR-022` captures
  an effect's.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  # protects: platform/FR-121 -- a durable listener runs only after its emitter commits

  require Ash.Query

  alias Lagrange.Outbox.SignalReceipt
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.Postings.Document
  alias Lagrange.Platform.TestSupport.TenantNote

  @worker AshOban.Signals.Worker

  setup do
    {user, _password} = Generators.Accounts.user()
    tenant = Generators.Tenancy.active_tenant()
    Generators.Accounts.membership(user, tenant)
    %{tenant: tenant, user: user}
  end

  defp post(document_id, %{tenant: tenant, user: user}) do
    Document
    |> Ash.ActionInput.for_action(:post, %{document_id: document_id},
      tenant: tenant.id,
      actor: user,
      authorize?: false
    )
    |> Ash.run_action()
  end

  @tag scenario: "platform/FR-121/S1"
  test "a rolled-back posting triggers no recalculation", ctx do
    document_id = Ash.UUID.generate()

    assert {:error, :posting_failed} =
             TestRepo.transaction(fn ->
               :ok = post(document_id, ctx)
               TestRepo.rollback(:posting_failed)
             end)

    refute_enqueued(worker: @worker)
    refute_received {:recalculated, ^document_id, _tenant, _actor}
  end

  @tag subject: "platform/FR-121/a-committed-posting-runs-its-listener-as-its-tenant-and-person"
  test "a committed posting recalculates after the commit as its tenant and person", ctx do
    document_id = Ash.UUID.generate()

    assert :ok = post(document_id, ctx)
    refute_received {:recalculated, ^document_id, _tenant, _actor}

    assert [job] = all_enqueued(worker: @worker)
    assert job.queue == "effects"
    assert job.args["tenant"] == ctx.tenant.id
    assert job.args["actor"]["id"] == ctx.user.id

    assert :ok = perform_job(@worker, job.args)
    assert_received {:recalculated, ^document_id, tenant_id, user_id}
    assert {tenant_id, user_id} == {ctx.tenant.id, ctx.user.id}
  end

  defp posted(ctx) do
    document_id = Ash.UUID.generate()
    :ok = post(document_id, ctx)
    [job] = all_enqueued(worker: @worker)
    {document_id, job}
  end

  defp notes(%{tenant: tenant}) do
    TenantNote |> Ash.read!(tenant: tenant.id, authorize?: false) |> Enum.map(& &1.body)
  end

  defp receipts do
    SignalReceipt
    |> Ash.Query.filter(listener == "Lagrange.Platform.TestSupport.Postings.Ledger.recalculate")
    |> Ash.read!(authorize?: false)
  end

  defp perform(job) do
    perform_job(@worker, job.args)
  rescue
    error -> {:raised, error}
  end

  @tag scenario: "platform/FR-121/S2"
  test "a repeated job takes effect once", ctx do
    {document_id, job} = posted(ctx)

    assert :ok = perform(job)
    assert_received {:recalculated, ^document_id, _tenant, _actor}
    assert [%{signal_id: signal_id, tenant_id: tenant_id}] = receipts()
    assert signal_id == job.args["payload"]["signal_id"]
    assert tenant_id == ctx.tenant.id

    assert :ok = perform(job)
    refute_received {:recalculated, ^document_id, _tenant, _actor}
    assert notes(ctx) == ["recalculated #{document_id}"]
    assert length(receipts()) == 1
  end

  @tag scenario: "platform/FR-121/S3"
  test "a failed listener leaves no receipt", ctx do
    {document_id, job} = posted(ctx)

    Process.put(:recalculate_fails, true)
    refute perform(job) == :ok
    assert receipts() == []
    assert notes(ctx) == []

    Process.delete(:recalculate_fails)
    assert :ok = perform(job)
    assert_received {:recalculated, ^document_id, tenant_id, user_id}
    assert {tenant_id, user_id} == {ctx.tenant.id, ctx.user.id}
    assert length(receipts()) == 1
  end
end
