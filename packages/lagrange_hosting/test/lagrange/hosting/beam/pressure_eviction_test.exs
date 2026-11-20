defmodule Lagrange.Hosting.Beam.PressureEvictionTest do
  @moduledoc """
  A start short of memory stops idle sandboxes until it fits: idle previews
  of any owner first, then, while production eviction is on, idle
  always-running sandboxes, the lowest plan first and the least recently
  visited first within a plan. An evicted production sandbox stays stopped
  through boot recovery and wakes on its next request.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Hosting.Beam.Eviction
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.BootRecovery
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Hosting.Workers.RequestActivityScrapeWorker
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @mb 512

  setup do
    stack = Mechanism.install(:healthy, stack: :evicting)

    with_config(:lagrange_hosting, [
      {Placements,
       mechanisms: [Mechanism],
       pressure_limit: nil,
       launch_limit: nil,
       local_memory_mb: 3 * @mb,
       admission_wait_ms: 0},
      {Eviction, rewarm_spare_mb: 0}
    ])

    capture_log(fn -> :ok = Placements.register_local() end)
    scraped()
    {:ok, stack: stack}
  end

  describe "who is evicted first" do
    @tag scenario: "sandbox/FR-325/S1"
    test "an idle preview of another owner goes before an idle production app", ctx do
      production = running(ctx, :pro, idle_minutes: 3000)
      preview = running(ctx, :free, idle_minutes: 30)
      _full = running(ctx, :free, idle_minutes: 1)

      assert [%{sandbox_id: id, freed_mb: @mb}] = make_room()
      assert id == preview.id
      assert state(preview) == :stopped
      assert state(production) == :running
    end

    @tag scenario: "sandbox/FR-325/S1"
    test "previews go least recently visited first, a never-visited one before all", ctx do
      older = running(ctx, :free, idle_minutes: 90)
      never = running(ctx, :free, idle_minutes: nil)
      newer = running(ctx, :free, idle_minutes: 20)

      assert [%{sandbox_id: first}] = make_room()
      assert first == never.id
      _refilled = running(ctx, :free, idle_minutes: 1)
      assert [%{sandbox_id: second}] = make_room()
      assert second == older.id
      assert state(newer) == :running
    end

    @tag scenario: "sandbox/FR-325/S2"
    test "a recently visited sandbox and the one being placed are never evicted", ctx do
      recent = running(ctx, :free, idle_minutes: 2)
      kept = running(ctx, :pro, idle_minutes: 5)
      placing = running(ctx, :free, idle_minutes: 3000)

      assert Eviction.make_room(@mb, :any, placing.id) == []
      assert Enum.map([recent, kept, placing], &state/1) == [:running, :running, :running]
    end

    @tag scenario: "sandbox/FR-325/S2"
    test "nothing is evicted while the request-activity signal is stale", ctx do
      stale = running(ctx, :free, idle_minutes: 3000)
      _ = running(ctx, :free, idle_minutes: 3000)
      _ = running(ctx, :free, idle_minutes: 3000)
      TestRepo.query!("UPDATE oban_jobs SET completed_at = now() - interval '1 day'")

      assert make_room() == []
      assert state(stale) == :running
    end
  end

  describe "production eviction" do
    @tag scenario: "sandbox/FR-329/S1"
    test "is on by default, the lowest plan first and the least visited first within it",
         ctx do
      business = running(ctx, :business, idle_minutes: 4500)
      pro_recent = running(ctx, :pro, idle_minutes: 1500)
      pro_old = running(ctx, :pro, idle_minutes: 3000)

      assert [%{sandbox_id: first}] = make_room()
      assert first == pro_old.id
      _refilled = running(ctx, :free, idle_minutes: 1)
      assert [%{sandbox_id: second}] = make_room()
      assert second == pro_recent.id
      assert state(business) == :running
    end

    @tag scenario: ["sandbox/FR-329/S2", "tenancy/FR-012/S3"]
    test "an active free user's start evicts an idle paid app when nothing lower remains",
         ctx do
      paid = running(ctx, :pro, idle_minutes: 3000)
      _busy = running(ctx, :free, idle_minutes: 1)
      _busy = running(ctx, :business, idle_minutes: 1)
      start = starting(ctx, :free)

      assert {:ok, %ExSandbox.Sandbox{}} = Placements.place(Mechanism, sandbox(start))
      assert state(paid) == :stopped
      assert %Placement{memory_mb: @mb} = placement(start)
    end

    @tag scenario: "sandbox/FR-329/S3"
    test "off in the application environment, production is never evicted", ctx do
      with_config(:lagrange_hosting, evict_production_under_pressure: false)
      production = running(ctx, :pro, idle_minutes: 3000)
      _ = running(ctx, :business, idle_minutes: 3000)
      _ = running(ctx, :enterprise, idle_minutes: 3000)

      assert make_room() == []
      assert state(production) == :running
    end

    @tag scenario: "sandbox/FR-335/S1"
    test "an operator turns it off on the gateway and the next start evicts none", ctx do
      production = running(ctx, :pro, idle_minutes: 3000)
      _ = running(ctx, :business, idle_minutes: 3000)
      _ = running(ctx, :enterprise, idle_minutes: 3000)

      {:ok, gateway} =
        Lagrange.Hosting.set_production_eviction(local_gateway(), false, authorize?: false)

      assert gateway.evict_production == false
      refute Eviction.production?(gateway)
      assert make_room() == []
      assert state(production) == :running

      {:ok, _} = Lagrange.Hosting.set_production_eviction(gateway, nil, authorize?: false)
      assert [%{sandbox_id: id}] = make_room()
      assert id == production.id
    end
  end

  describe "an evicted production app" do
    @tag scenario: "sandbox/FR-334/S1"
    test "stays stopped through boot recovery and its stop names the eviction", ctx do
      production = running(ctx, :pro, idle_minutes: 3000)
      _ = running(ctx, :business, idle_minutes: 1)
      _ = running(ctx, :enterprise, idle_minutes: 1)
      [_] = make_room()
      Mechanism.set_status(production, :stopped)

      assert %{recovered: 0} = BootRecovery.run()
      assert state(production) == :stopped
      assert all_enqueued(worker: ColdStartWorker) == []

      assert [%{failure_detail: "evicted: freed 512MB" <> _}] =
               OperationRecord
               |> Ash.Query.filter(sandbox_ref == ^production.id and action == :stop)
               |> Ash.read!(authorize?: false)
    end

    @tag scenario: "sandbox/FR-334/S2"
    test "is woken by its next request's start", ctx do
      production = running(ctx, :pro, idle_minutes: 3000)
      _ = running(ctx, :business, idle_minutes: 1)
      _ = running(ctx, :enterprise, idle_minutes: 1)
      [_] = make_room()
      Mechanism.set_status(production, :stopped)

      assert :ok =
               perform_job(ColdStartWorker, %{
                 "environment_id" => production.environment_ref,
                 "owed" => true
               })

      assert state(production) == :running
    end
  end

  describe "re-warming an evicted production app" do
    @tag scenario: "sandbox/FR-329/S1"
    test "a production app visited within the day is not evicted", ctx do
      production = running(ctx, :pro, idle_minutes: 600)
      _ = running(ctx, :business, idle_minutes: 1)
      _ = running(ctx, :enterprise, idle_minutes: 1)

      assert make_room() == []
      assert state(production) == :running
    end

    @tag scenario: "sandbox/FR-336/S1"
    test "starts again once a gateway has room", ctx do
      production = running(ctx, :pro, idle_minutes: 3000)
      _ = running(ctx, :business, idle_minutes: 1)
      _ = running(ctx, :enterprise, idle_minutes: 1)
      [_] = make_room()
      Mechanism.set_status(production, :stopped)

      assert Eviction.rewarm() == [production.environment_ref]

      assert [%{args: %{"environment_id" => env, "owed" => true}}] =
               all_enqueued(worker: ColdStartWorker)

      assert env == production.environment_ref
    end

    @tag scenario: "sandbox/FR-336/S2"
    test "stays stopped while no gateway has room", ctx do
      production = running(ctx, :pro, idle_minutes: 3000)
      _ = running(ctx, :business, idle_minutes: 1)
      _ = running(ctx, :enterprise, idle_minutes: 1)
      [_] = make_room()
      Mechanism.set_status(production, :stopped)
      _filled = running(ctx, :free, idle_minutes: 1)

      assert Eviction.rewarm() == []
      assert all_enqueued(worker: ColdStartWorker) == []
    end

    @tag scenario: "sandbox/FR-336/S2"
    test "leaves the spare free for a start someone waits on", ctx do
      production = running(ctx, :pro, idle_minutes: 3000)
      _ = running(ctx, :business, idle_minutes: 1)
      _ = running(ctx, :enterprise, idle_minutes: 1)
      [_] = make_room()
      Mechanism.set_status(production, :stopped)
      with_config(:lagrange_hosting, [{Eviction, rewarm_spare_mb: @mb}])

      assert Eviction.rewarm() == []
      assert all_enqueued(worker: ColdStartWorker) == []
    end
  end

  defp make_room, do: Eviction.make_room(@mb, :any, Ash.UUID.generate())

  defp running(ctx, plan, idle_minutes: minutes) do
    record = starting(ctx, plan)
    {:ok, _} = Placements.place(Mechanism, sandbox(record))
    Mechanism.set_status(record, :running)

    running =
      Ash.update!(record, %{address: "127.0.0.1:1"}, action: :mark_running, authorize?: false)

    long_ago = DateTime.add(DateTime.utc_now(), -5, :day)
    visited = minutes && DateTime.add(DateTime.utc_now(), -minutes, :minute)

    TestRepo.query!(
      "UPDATE hosting_records SET last_request_at = $1, state_changed_at = $2 WHERE id = $3",
      [visited, long_ago, running.id]
    )

    running
  end

  defp starting(ctx, plan) do
    environment = environment(plan)

    SandboxRecord
    |> Ash.Changeset.for_create(
      :provision,
      %{
        id: Ash.UUID.generate(),
        owner_ref: environment.owner_ref,
        environment_ref: environment.id,
        template_ref: "conformance-template",
        mechanism: ctx.stack,
        memory_limit_mb: @mb
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.update!(%{}, action: :mark_starting, authorize?: false)
  end

  defp sandbox(record) do
    %ExSandbox.Sandbox{
      id: record.id,
      owner_ref: record.owner_ref,
      template_ref: "conformance-template",
      memory_limit_mb: @mb
    }
  end

  defp environment(plan) do
    tenant = Tenancy.active_tenant()

    TestRepo.query!("UPDATE tenants SET plan = $1 WHERE id = $2", [
      to_string(plan),
      Ecto.UUID.dump!(tenant.id)
    ])

    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "site"},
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

  defp scraped do
    now = DateTime.utc_now()

    TestRepo.insert!(%Oban.Job{
      worker: inspect(RequestActivityScrapeWorker),
      queue: "hosting_idle",
      args: %{},
      state: "completed",
      attempt: 1,
      attempted_at: now,
      completed_at: now,
      meta: %{"authoritative" => true}
    })
  end

  defp placement(record) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^record.id and active == true)
    |> Ash.read_one!(authorize?: false)
  end

  defp local_gateway do
    Gateway
    |> Ash.Query.filter(is_nil(launch_target))
    |> Ash.read_one!(authorize?: false)
  end

  defp state(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false).state
end
