defmodule Lagrange.Outbox.ReceiptRetryTest do
  @moduledoc """
  `platform/FR-153`: an operator's retry and discard of an effect's receipt
  act on its job, and the receipt shows the job's state.
  """
  use Lagrange.Platform.DataCase, async: true

  # protects: platform/FR-153 -- the receipt's retry and discard are the only retry path, and they act on the job

  require Ash.Query

  alias Lagrange.Outbox.Run
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Resource.Effects
  alias Lagrange.Resource.Effects.Testing

  @worker "Lagrange.Outbox.Workers.RunEffect"

  setup do
    %{tenant: Generators.Tenancy.active_tenant()}
  end

  defp record(key, tenant_id, retry) do
    Lagrange.Outbox.record(%{
      effect: :send_invitation,
      key: key,
      resource: Lagrange.Accounts.Invitation,
      action: :invite,
      tenant_id: tenant_id,
      payload: %{"tenant_id" => tenant_id},
      retry: retry
    })
  end

  defp receipt(key, tenant_id) do
    Run
    |> Ash.Query.filter(effect == "send_invitation" and key == ^key and tenant_id == ^tenant_id)
    |> Ash.read_one!(authorize?: false, load: [:state, :attempts, :last_error])
  end

  defp job(receipt) do
    Repo.one!(
      from(j in Oban.Job,
        where: j.worker == @worker,
        where: fragment("? @> ?", j.args, ^%{"receipt_id" => receipt.id})
      )
    )
  end

  defp failing do
    Effects.bind(:send_invitation, fn _payload, _context -> {:error, :timeout} end)
  end

  defp succeeding do
    parent = self()

    Effects.bind(:send_invitation, fn payload, _context ->
      send(parent, {:ran, payload})
      :ok
    end)
  end

  @tag scenario: "platform/FR-153/S1"
  test "retrying a discarded effect's receipt completes its job and the receipt is done",
       %{tenant: tenant} do
    failing()
    assert {:ok, :recorded} = record("r1", tenant.id, 3)
    for _attempt <- 1..3, do: Testing.run_effects()

    discarded = receipt("r1", tenant.id)
    assert job(discarded).state == "discarded"
    assert discarded.state == :discarded

    succeeding()
    assert {:ok, _retried} = Lagrange.Outbox.retry_run(discarded, authorize?: false)
    Testing.run_effects()

    assert_received {:ran, _payload}
    assert job(discarded).state == "completed"

    done = receipt("r1", tenant.id)
    assert %DateTime{} = done.done_at
    assert done.state == :done
  end

  @tag scenario: "platform/FR-153/S2"
  test "discarding a retrying effect's receipt cancels its job and runs no further attempt",
       %{tenant: tenant} do
    failing()
    assert {:ok, :recorded} = record("r2", tenant.id, 3)
    Testing.run_effects()

    retrying = receipt("r2", tenant.id)
    assert job(retrying).state == "retryable"
    assert retrying.state == :retrying

    assert {:ok, _discarded} = Lagrange.Outbox.discard_run(retrying, authorize?: false)
    assert job(retrying).state == "cancelled"

    succeeding()
    Testing.run_effects()
    refute_received {:ran, _payload}

    discarded = receipt("r2", tenant.id)
    assert discarded.done_at == nil
    assert discarded.state == :discarded
    assert job(retrying).state == "cancelled"
  end
end
