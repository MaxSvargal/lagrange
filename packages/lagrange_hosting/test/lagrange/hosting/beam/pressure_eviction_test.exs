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
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Beam.WorkspaceHome
  alias Lagrange.Hosting.Beam.WorkspaceHomes
  alias Lagrange.Hosting.BootRecovery
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.AwaitCapacity
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Hosting.Workers.RequestActivityScrapeWorker
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @mb 512
  @client ExSandbox.Mechanism.Gateway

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
      visit(production, minutes_ago: 60)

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
      visit(production, minutes_ago: 60)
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
      visit(production, minutes_ago: 60)
      with_config(:lagrange_hosting, [{Eviction, rewarm_spare_mb: @mb}])

      assert Eviction.rewarm() == []
      assert all_enqueued(worker: ColdStartWorker) == []
    end
  end

  describe "re-warming only a recently visited site" do
    @tag scenario: "sandbox/FR-347/S1"
    test "an evicted site requested an hour ago starts again", ctx do
      site = evicted(ctx)
      visit(site, minutes_ago: 60)

      assert Eviction.rewarm() == [site.environment_ref]

      assert [%{args: %{"environment_id" => env, "owed" => true}}] =
               all_enqueued(worker: ColdStartWorker)

      assert env == site.environment_ref
    end

    @tag scenario: "sandbox/FR-347/S2"
    test "an evicted site last requested two days ago stays asleep until its next request",
         ctx do
      site = evicted(ctx)
      visit(site, minutes_ago: 2 * 24 * 60)

      assert Eviction.rewarm() == []
      assert all_enqueued(worker: ColdStartWorker) == []
      assert state(site) == :stopped

      request(site)
      assert state(site) == :running
    end

    @tag scenario: "sandbox/FR-347/S2"
    test "a window of zero re-warms an evicted site whatever its last request", ctx do
      with_config(:lagrange_hosting, [{Eviction, rewarm_spare_mb: 0, rewarm_visited_within_ms: 0}])

      site = evicted(ctx)
      visit(site, minutes_ago: 2 * 24 * 60)

      assert Eviction.rewarm() == [site.environment_ref]
    end
  end

  describe "a gateway client's start, remote first" do
    setup do
      remote =
        Gateway
        |> Ash.Changeset.for_create(
          :register,
          %{
            node_name: "gw-#{System.unique_integer([:positive])}",
            launch_target: "acme-gw@10.77.0.2",
            max_sandboxes: 10,
            memory_total_mb: 2 * @mb,
            hardening_available: true
          },
          authorize?: false
        )
        |> Ash.create!()
        |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
        |> Ash.update!()

      with_config(:lagrange_hosting, [
        {Placements,
         mechanisms: [Mechanism, @client],
         pressure_limit: nil,
         launch_limit: nil,
         local_memory_mb: 3 * @mb,
         admission_wait_ms: 0},
        {Links, routing: true, ready: [remote.id]}
      ])

      {:ok, remote: remote}
    end

    @tag scenario: "sandbox/FR-337/S1"
    test "goes to the remote gateway while it has room, then to the local one", ctx do
      first = running(ctx, :free, idle_minutes: 1, via: @client)
      second = running(ctx, :free, idle_minutes: 1, via: @client)
      third = running(ctx, :free, idle_minutes: 1, via: @client)

      assert placement(first).gateway_id == ctx.remote.id
      assert placement(second).gateway_id == ctx.remote.id
      assert placement(third).gateway_id == local_gateway().id

      assert home(first).gateway_id == ctx.remote.id
      assert home(second).gateway_id == ctx.remote.id
      assert home(third).gateway_id == local_gateway().id
    end

    @tag scenario: "sandbox/FR-337/S1"
    test "a new home on the platform gateway is a fallback, warned with its reason", ctx do
      remote_log =
        capture_log([level: :warning], fn ->
          for _ <- 1..2, do: running(ctx, :free, idle_minutes: 1, via: @client)
        end)

      refute remote_log =~ "homes a workspace on the platform"

      fallback_log =
        capture_log([level: :warning], fn ->
          start = running(ctx, :free, idle_minutes: 1, via: @client)
          assert home(start).gateway_id == local_gateway().id
          send(self(), {:workspace, start.owner_ref, start.environment_ref})
        end)

      assert_received {:workspace, owner, environment}
      assert fallback_log =~ "[warning]"
      assert fallback_log =~ "homes a workspace on the platform"
      assert fallback_log =~ "#{owner}/workspaces/#{environment}"
      assert fallback_log =~ "no remote gateway has room"

      with_config(:lagrange_hosting, [{Links, routing: false}])

      routing_log =
        capture_log([level: :warning], fn ->
          running(ctx, :free, idle_minutes: 1, via: @client)
        end)

      assert routing_log =~ "no gateway link routes"
    end

    @tag scenario: "sandbox/FR-337/S2"
    test "with no room anywhere, evicts on the remote gateway and starts there", ctx do
      remote_idle = running(ctx, :free, idle_minutes: 30, via: @client)
      _remote_idle = running(ctx, :free, idle_minutes: 20, via: @client)
      local_idle = for _ <- 1..3, do: running(ctx, :free, idle_minutes: 40)
      start = starting(ctx, :free)

      assert {:ok, _sandbox} = Placements.place(@client, sandbox(start))
      assert state(remote_idle) == :stopped
      assert Enum.all?(local_idle, &(state(&1) == :running))
      assert placement(start).gateway_id == ctx.remote.id
    end

    @tag scenario: "sandbox/FR-337/S2"
    test "evicts on the local gateway only when the remote one frees no room", ctx do
      _busy = for _ <- 1..2, do: running(ctx, :free, idle_minutes: 1, via: @client)
      local_idle = running(ctx, :free, idle_minutes: 40)
      _local = for _ <- 1..2, do: running(ctx, :free, idle_minutes: 30)
      start = starting(ctx, :free)

      assert {:ok, _sandbox} = Placements.place(@client, sandbox(start))
      assert state(local_idle) == :stopped
      assert placement(start).gateway_id == local_gateway().id
    end

    @tag scenario: "sandbox/FR-337/S1"
    test "a start waits for a remote gateway at its launch limit, not for the local one", ctx do
      with_config(:lagrange_hosting, [
        {Placements,
         mechanisms: [Mechanism, @client],
         pressure_limit: nil,
         launch_limit: 1,
         local_memory_mb: 3 * @mb,
         admission_wait_ms: 0}
      ])

      launching = starting(ctx, :free)
      waiting = starting(ctx, :free)

      assert {:ok, _sandbox} = Placements.place(@client, sandbox(launching))
      assert {:error, :no_capacity} = Placements.place(@client, sandbox(waiting))
      assert placement(launching).gateway_id == ctx.remote.id
      assert placement(waiting) == nil
    end

    @tag scenario: "sandbox/FR-337/S3"
    test "a remote gateway whose link has not answered takes no start", ctx do
      with_config(:lagrange_hosting, [{Links, routing: true, ready: []}])
      start = running(ctx, :free, idle_minutes: 1, via: @client)

      assert placement(start).gateway_id == local_gateway().id
      assert home(start).gateway_id == local_gateway().id
    end

    @tag scenario: "sandbox/FR-337/S4"
    test "a workspace homed on the remote gateway starts there with less room", ctx do
      _busy = running(ctx, :free, idle_minutes: 1, via: @client)
      start = starting(ctx, :free)
      claim_home(start, ctx.remote.id)

      assert {:ok, _sandbox} = Placements.place(@client, sandbox(start))
      assert placement(start).gateway_id == ctx.remote.id
    end

    @tag scenario: "sandbox/FR-337/S4"
    test "a workspace homed on the platform gateway starts there while the remote has room",
         ctx do
      start = starting(ctx, :free)
      claim_home(start, local_gateway().id)

      assert {:ok, _sandbox} = Placements.place(@client, sandbox(start))
      assert placement(start).gateway_id == local_gateway().id
    end
  end

  describe "the eviction floor, with both idle windows at zero" do
    setup do
      with_config(:lagrange_hosting, [
        {Eviction, rewarm_spare_mb: 0, evict_idle_ms: 0, evict_production_idle_ms: 0}
      ])
    end

    @tag scenario: "sandbox/FR-329/S4"
    test "round-robin requests over more sites than fit keep the first that fit up", ctx do
      start_supervised!({Registry, keys: :unique, name: Lagrange.Hosting.StatusWatcher.Registry})

      sites = for _ <- 1..5, do: stopped(ctx, :pro)

      rounds =
        for _round <- 1..4 do
          for site <- sites do
            before = activity(sites)
            request(site)
            assert Enum.count(sites, &(state(&1) == :running)) <= 3
            assert_no_eviction_within_floor(before)
          end

          evictions(sites)
        end

      assert [first_round | later] = rounds
      assert Enum.all?(later, &(&1 == first_round))
      {up, waiting} = Enum.split(sites, 3)
      assert Enum.map(up, &state/1) == [:running, :running, :running]
      assert Enum.map(waiting, &state/1) == [:starting, :starting]
      assert Enum.all?(waiting, &Placements.waiting?(&1.id))
    end

    @tag scenario: "sandbox/FR-325/S3"
    test "a sandbox that has just started and was never visited is no candidate", ctx do
      just_started = for plan <- [:free, :pro, :business], do: fresh(ctx, plan)

      assert make_room() == []
      assert Enum.map(just_started, &state/1) == [:running, :running, :running]
    end

    @tag scenario: "sandbox/FR-325/S3"
    test "previews visited within the floor stay until one is idle past it", ctx do
      recent = running(ctx, :free, idle_minutes: 1)
      older = running(ctx, :free, idle_minutes: 3)
      _never = fresh(ctx, :free)

      assert make_room() == []
      assert state(older) == :running

      TestRepo.query!(
        "UPDATE hosting_records SET last_request_at = clock_timestamp() - interval '6 minutes' WHERE id = $1",
        [older.id]
      )

      assert [%{sandbox_id: id}] = make_room()
      assert id == older.id
      assert state(recent) == :running
    end

    @tag scenario: "sandbox/FR-325/S4"
    test "a configured window longer than the floor still decides", ctx do
      with_config(:lagrange_hosting, [
        {Eviction,
         rewarm_spare_mb: 0, evict_floor_ms: :timer.minutes(1), evict_idle_ms: :timer.minutes(30)}
      ])

      inside_window = running(ctx, :free, idle_minutes: 20)
      past_window = running(ctx, :free, idle_minutes: 40)
      _full = running(ctx, :free, idle_minutes: 2)

      assert [%{sandbox_id: id}] = make_room()
      assert id == past_window.id
      assert state(inside_window) == :running
    end

    @tag scenario: "sandbox/FR-336/S3"
    test "an evicted app's re-warm and next request stop nothing inside the floor", ctx do
      with_config(:lagrange_hosting, [{Eviction, rewarm_spare_mb: 0}])
      evicted = running(ctx, :pro, idle_minutes: 3000)
      _ = fresh(ctx, :pro)
      _ = fresh(ctx, :pro)
      assert [%{sandbox_id: id}] = make_room()
      assert id == evicted.id
      visit(evicted, minutes_ago: 60)

      with_config(:lagrange_hosting, [
        {Eviction, rewarm_spare_mb: 0, evict_idle_ms: 0, evict_production_idle_ms: 0}
      ])

      filled = fresh(ctx, :pro)
      before = activity([filled])

      assert Eviction.rewarm() == []
      assert all_enqueued(worker: ColdStartWorker) == []

      request(evicted)
      assert state(evicted) == :starting
      assert Placements.waiting?(evicted.id)
      assert state(filled) == :running
      assert_no_eviction_within_floor(before)
    end
  end

  defp make_room, do: Eviction.make_room(@mb, :any, Ash.UUID.generate())

  defp evicted(ctx) do
    site = running(ctx, :pro, idle_minutes: 3000)
    _ = running(ctx, :business, idle_minutes: 1)
    _ = running(ctx, :enterprise, idle_minutes: 1)
    [%{sandbox_id: id}] = make_room()
    assert id == site.id
    Mechanism.set_status(site, :stopped)
    site
  end

  defp visit(record, minutes_ago: minutes) do
    TestRepo.query!("UPDATE hosting_records SET last_request_at = $1 WHERE id = $2", [
      DateTime.add(DateTime.utc_now(), -minutes, :minute),
      record.id
    ])
  end

  defp fresh(ctx, plan) do
    record = starting(ctx, plan)
    {:ok, _} = Placements.place(Mechanism, sandbox(record))
    Mechanism.set_status(record, :running)
    Ash.update!(record, %{address: "127.0.0.1:1"}, action: :mark_running, authorize?: false)
  end

  defp stopped(ctx, plan) do
    record = starting(ctx, plan)
    Mechanism.set_status(record, :stopped)
    Ash.update!(record, %{}, action: :mark_stopped, authorize?: false)
  end

  defp request(record) do
    case state(record) do
      :running ->
        TestRepo.query!(
          "UPDATE hosting_records SET last_request_at = clock_timestamp() WHERE id = $1",
          [record.id]
        )

      :starting ->
        perform_job(AwaitCapacity, %{"sandbox_id" => record.id})

      :stopped ->
        perform_job(ColdStartWorker, %{
          "environment_id" => record.environment_ref,
          "visitor" => true
        })
    end
  end

  defp activity(records) do
    for record <- records, into: %{} do
      %{last_request_at: visited, state_changed_at: changed} =
        Ash.get!(SandboxRecord, record.id, authorize?: false)

      {record.id, Enum.max([visited, changed], &later_or_nil/2)}
    end
  end

  defp later_or_nil(nil, _other), do: false
  defp later_or_nil(_at, nil), do: true
  defp later_or_nil(at, other), do: DateTime.compare(at, other) != :lt

  defp assert_no_eviction_within_floor(activity) do
    floor_ms = :timer.minutes(5)

    for {id, at} <- activity, %{occurred_at: evicted_at} <- eviction_records([id]) do
      refute at && DateTime.after?(evicted_at, at) &&
               DateTime.diff(evicted_at, at, :millisecond) < floor_ms,
             "#{id} was evicted #{DateTime.diff(evicted_at, at, :millisecond)}ms after its start or last request"
    end
  end

  defp evictions(records), do: records |> Enum.map(& &1.id) |> eviction_records() |> length()

  defp eviction_records(ids) do
    prefix = Eviction.evicted_detail() <> "%"

    OperationRecord
    |> Ash.Query.filter(sandbox_ref in ^ids and action == :stop and like(failure_detail, ^prefix))
    |> Ash.read!(authorize?: false)
  end

  defp running(ctx, plan, opts) do
    minutes = Keyword.fetch!(opts, :idle_minutes)
    record = starting(ctx, plan)
    {:ok, _} = Placements.place(Keyword.get(opts, :via, Mechanism), sandbox(record))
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

  defp workspace(record), do: "#{record.owner_ref}/workspaces/#{record.environment_ref}"

  defp home(record), do: WorkspaceHomes.home_row(workspace(record))

  defp claim_home(record, gateway_id),
    do:
      Ash.create!(WorkspaceHome, %{workspace: workspace(record), gateway_id: gateway_id},
        action: :claim,
        authorize?: false
      )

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
