defmodule Lagrange.Hosting.BootRecoveryBatchesTest do
  @moduledoc "Boot recovery queues owed starts in batches, each after the last has left `starting` (`deployment/FR-344`)."
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import LagrangeTestKit.Events

  alias Lagrange.Hosting.BootRecovery
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @moduletag scenario: "deployment/FR-344/S1"

  @batch [:lagrange, :hosting, :boot_recovery, :batch]

  setup do
    listen(@batch)
    {:ok, stack: Mechanism.install(:healthy, stack: :recording)}
  end

  test "three lost sandboxes start two, then one once the first two have left starting",
       %{stack: stack} do
    tenant = pro_tenant()
    records = for name <- ~w(a b c), do: lost(stack, environment(tenant, name))

    recovery =
      Task.async(fn ->
        BootRecovery.run(batch: 2, batch_timeout_ms: 30_000, batch_poll_ms: 20)
      end)

    assert_event(@batch, %{index: 1, of: 2, environments: first}, 5_000)
    assert length(first) == 2
    assert Enum.all?(records, &(reload(&1).state == :starting))
    refute_event(@batch, %{index: 2}, 100)
    assert length(all_enqueued(worker: ColdStartWorker)) == 2

    for record <- records, record.environment_ref in first do
      Ash.update!(reload(record), %{}, action: :mark_stopped, authorize?: false)
    end

    assert_event(@batch, %{index: 2, environments: [_third]}, 5_000)
    assert %{recovered: 3} = Task.await(recovery, 10_000)
    assert length(all_enqueued(worker: ColdStartWorker)) == 3
  end

  test "a batch that never leaves starting holds the next one only until its timeout",
       %{stack: stack} do
    tenant = pro_tenant()

    for name <- ~w(a b), do: lost(stack, environment(tenant, name))

    recovery =
      Task.async(fn -> BootRecovery.run(batch: 1, batch_timeout_ms: 300, batch_poll_ms: 10) end)

    assert_event(@batch, %{index: 1}, 5_000)
    refute_event(@batch, %{index: 2}, 150)
    assert {%{waited_ms: waited}, _metadata} = assert_event(@batch, %{index: 2}, 5_000)
    assert waited >= 300
    assert %{recovered: 2} = Task.await(recovery, 10_000)
    assert length(all_enqueued(worker: ColdStartWorker)) == 2
  end

  @tag scenario: "deployment/FR-344/S2"
  test "a start that fails to queue goes out again with the next batch", %{stack: stack} do
    tenant = pro_tenant()
    records = for name <- ~w(a b), do: lost(stack, environment(tenant, name))

    request = fn environment, opts ->
      if Process.put(:refused, true) == nil,
        do: {:error, :busy},
        else: ColdStartWorker.request(environment, opts)
    end

    assert %{recovered: 2} =
             BootRecovery.run(
               batch: 1,
               batch_timeout_ms: 50,
               batch_poll_ms: 10,
               request: request
             )

    assert_event(@batch, %{index: 1, environments: []})
    assert_event(@batch, %{index: 2, environments: queued})
    assert Enum.sort(queued) == Enum.sort(Enum.map(records, & &1.environment_ref))
    assert length(all_enqueued(worker: ColdStartWorker)) == 2
  end

  @tag scenario: "deployment/FR-344/S2"
  test "starts that never queue are marked failed and named, none left starting",
       %{stack: stack} do
    tenant = pro_tenant()
    records = for name <- ~w(a b c), do: lost(stack, environment(tenant, name))

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert %{recovered: 0} =
                 BootRecovery.run(
                   batch: 2,
                   batch_timeout_ms: 50,
                   batch_poll_ms: 10,
                   request: fn _environment, _opts -> raise "queue down" end
                 )
      end)

    for record <- records do
      assert %{state: :failed, failure_reason: :mechanism_error} = reload(record)
      assert log =~ record.id
    end

    assert log =~ "marked failed for the host-failure relaunch"
    assert all_enqueued(worker: ColdStartWorker) == []
  end

  test "a hello during a pass runs one more pass after it, not one per hello",
       %{stack: stack} do
    lost(stack, environment(pro_tenant(), "a"))
    request = fn _environment, _opts -> {:ok, nil} end

    pass =
      Task.async(fn ->
        send(self(), :again)
        send(self(), :again)
        BootRecovery.on_hello(%{}, request: request)
      end)

    assert %{recovered: 1} = Task.await(pass, 10_000)
    assert_event(@batch, %{index: 1}, 5_000)
    assert_event(@batch, %{index: 1}, 5_000)
    refute_event(@batch, %{index: 1}, 100)
  end

  test "a hello while a pass runs asks that pass again and returns" do
    test = self()

    spawn_link(fn ->
      Process.register(self(), BootRecovery)
      send(test, :registered)

      receive do
        message -> send(test, {:holder, message})
      end
    end)

    assert_receive :registered
    assert BootRecovery.on_hello(%{}) == :queued
    assert_receive {:holder, :again}
  end

  defp pro_tenant do
    tenant = Tenancy.active_tenant()

    Lagrange.Platform.TestRepo.query!("UPDATE tenants SET plan = 'pro' WHERE id = $1", [
      Ecto.UUID.dump!(tenant.id)
    ])

    tenant
  end

  defp environment(tenant, name) do
    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "site-#{name}"},
        action: :create,
        authorize?: false
      )

    Ash.create!(
      Environment,
      %{
        project_id: project.id,
        name: "live",
        target_stack: :elixir,
        template_name: "elixir",
        purpose: :production
      },
      action: :create,
      authorize?: false
    )
  end

  defp lost(stack, environment) do
    record =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: environment.owner_ref,
          environment_ref: environment.id,
          template_ref: "conformance-template",
          mechanism: stack
        },
        authorize?: false
      )
      |> Ash.create!()
      |> Ash.update!(%{}, action: :mark_stopped, authorize?: false)

    Mechanism.set_status(record, :stopped)
    record
  end

  defp reload(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false)
end
