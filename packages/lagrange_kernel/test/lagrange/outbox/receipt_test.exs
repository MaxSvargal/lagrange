defmodule Lagrange.Outbox.ReceiptTest do
  @moduledoc """
  `platform/FR-152`: an effect's attempts live on its job. The outbox keeps
  one receipt per tenant, effect and key, done when an attempt succeeds; a
  job whose receipt is done finishes without running the effect.
  """
  use Lagrange.Platform.DataCase, async: true

  # protects: platform/FR-152 -- one place holds an effect's attempts, and a done receipt never runs again

  require Ash.Query

  alias Lagrange.Outbox.Run
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Resource.Effects
  alias Lagrange.Resource.Effects.Testing

  @worker "Lagrange.Outbox.Workers.RunEffect"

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
    |> Ash.read_one!(authorize?: false)
  end

  defp jobs(receipt) do
    Repo.all(
      from(j in Oban.Job,
        where: j.worker == @worker,
        where: fragment("? @> ?", j.args, ^%{"receipt_id" => receipt.id}),
        order_by: j.id
      )
    )
  end

  defp ran do
    receive do
      {:ran, payload} -> [payload["tenant_id"] | ran()]
    after
      0 -> []
    end
  end

  defp count_runs do
    parent = self()

    Effects.bind(:send_invitation, fn payload, _context ->
      send(parent, {:ran, payload})
      :ok
    end)
  end

  setup do
    %{tenant: Generators.Tenancy.active_tenant()}
  end

  @tag scenario: "platform/FR-152/S1"
  test "a failing effect's attempts and errors are its job's, and its receipt stays not done",
       %{tenant: tenant} do
    Effects.bind(:send_invitation, fn _payload, _context -> {:error, :timeout} end)
    assert {:ok, :recorded} = record("k1", tenant.id, 3)

    for _attempt <- 1..3, do: Testing.run_effects()

    receipt = receipt("k1", tenant.id)
    assert [job] = jobs(receipt)
    assert job.state == "discarded"
    assert job.attempt == 3
    assert length(job.errors) == 3
    assert Enum.all?(job.errors, &(&1["error"] =~ ":timeout"))
    assert receipt.done_at == nil

    for resource <- Ash.Domain.Info.resources(Lagrange.Outbox),
        name <- [:attempts, :attempt, :state, :last_error] do
      refute Ash.Resource.Info.attribute(resource, name),
             "#{inspect(resource)} stores #{name}; the job holds an effect's attempts"
    end
  end

  @tag scenario: "platform/FR-152/S2"
  test "an effect recorded again after its receipt is done does not run again",
       %{tenant: tenant} do
    count_runs()
    assert {:ok, :recorded} = record("k1", tenant.id, 3)
    Testing.run_effects()
    assert ran() == [tenant.id]
    assert %DateTime{} = receipt("k1", tenant.id).done_at

    assert {:ok, :duplicate} = record("k1", tenant.id, 3)
    Testing.run_effects()

    assert ran() == []
  end

  @tag scenario: "platform/FR-152/S4"
  test "a done receipt in one tenant does not suppress the same key in another",
       %{tenant: a} do
    b = Generators.Tenancy.active_tenant()
    count_runs()

    assert {:ok, :recorded} = record("k1", a.id, 3)
    Testing.run_effects()
    assert ran() == [a.id]

    assert {:ok, :recorded} = record("k1", b.id, 3)
    Testing.run_effects()

    assert ran() == [b.id]
    assert %DateTime{} = receipt("k1", b.id).done_at
  end
end

defmodule Lagrange.Outbox.ReceiptLockTest do
  @moduledoc """
  `platform/FR-152/S3`: two jobs for one receipt run at once, and the
  second completes without calling the target. It needs two real
  connections: inside the sandbox both jobs share one transaction and the
  receipt lock is never contended.
  """
  # Sync: shared_sandbox -- `:real_schemas` commits and sweeps every public table
  use Lagrange.Platform.DataCase, async: false

  # protects: platform/FR-152 -- a duplicate job never runs an effect its receipt already ran

  import Lagrange.Platform.TestSupport.Eventually

  require Ash.Query

  alias Lagrange.Outbox.Run
  alias Lagrange.Outbox.Workers.RunEffect
  alias Lagrange.Resource.Effects

  @moduletag :real_schemas

  defp waiting_on_a_lock? do
    %{rows: [[count]]} =
      Repo.query!(
        "SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock' AND query ILIKE '%effect_runs%'"
      )

    count > 0
  end

  defp entered(acc) do
    receive do
      {:entered, pid} -> entered([pid | acc])
    after
      0 -> acc
    end
  end

  @tag scenario: "platform/FR-152/S3"
  test "a duplicate job run beside the first completes without calling the target" do
    parent = self()
    key = "lock-#{System.unique_integer([:positive])}"

    Effects.bind(:send_invitation, fn _payload, _context ->
      send(parent, {:entered, self()})

      receive do
        :go -> :ok
      end
    end)

    assert {:ok, :recorded} =
             Lagrange.Outbox.record(%{
               effect: :send_invitation,
               key: key,
               resource: Lagrange.Accounts.Invitation,
               action: :invite,
               tenant_id: nil,
               payload: %{},
               retry: 3
             })

    receipt =
      Run
      |> Ash.Query.filter(effect == "send_invitation" and key == ^key)
      |> Ash.read_one!(authorize?: false)

    assert {:ok, _second} = Lagrange.Outbox.enqueue(receipt, 3)

    [first, second] =
      Repo.all(
        from(j in Oban.Job,
          where: fragment("? @> ?", j.args, ^%{"receipt_id" => receipt.id}),
          order_by: j.id
        )
      )

    one = Task.async(fn -> RunEffect.perform(%{first | attempt: 1}) end)
    assert_receive {:entered, holder}, 2_000

    two = Task.async(fn -> RunEffect.perform(%{second | attempt: 1}) end)

    others =
      eventually(fn ->
        case entered([]) do
          [] -> waiting_on_a_lock?() && []
          pids -> pids
        end
      end)

    for pid <- [holder | others], do: send(pid, :go)

    assert Task.await(one) == :ok
    assert Task.await(two) == :ok
    assert others == [], "the second job called the target its receipt had already run"
    assert %DateTime{} = Ash.get!(Run, receipt.id, authorize?: false).done_at
  end
end
