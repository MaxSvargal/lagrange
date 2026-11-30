defmodule Lagrange.Hosting.Deployments.AwaitCapacityTest do
  @moduledoc "A build that finds no room waits for it (`sandbox/FR-321`)."
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Artifact
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Publish.Phases

  @full {:error, {:sandbox_unavailable, :no_capacity}}

  # Each reading of the wait deadline's clock is 10 ms later, whatever the host's load.
  defp tick_clock do
    ticks = :counters.new(1, [])

    Phases.bind_clock(fn ->
      :counters.add(ticks, 1, 10)
      :counters.get(ticks, 1)
    end)
  end

  setup do
    with_config(:lagrange_hosting, [
      {Lagrange.Hosting.Publish, deploy_capacity_wait_ms: 150, deploy_capacity_recheck_ms: 1}
    ])

    tick_clock()
    :ok
  end

  defp world do
    owner_ref = Ash.UUID.generate()

    project =
      Ash.create!(Project, %{owner_ref: owner_ref, name: "waiting"},
        action: :create,
        authorize?: false
      )

    environment =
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

    %{
      actor: %{owner_ref: owner_ref},
      tenant_id: owner_ref,
      project_id: project.id,
      target: environment
    }
  end

  defp deployment(world, path) do
    commit = 20 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)

    artifact =
      Ash.create!(
        Artifact,
        %{
          owner_ref: world.actor.owner_ref,
          project_ref: world.project_id,
          source_environment_ref: world.target.id,
          commit_sha: commit,
          tree_sha: "t" <> commit,
          migration_versions: []
        },
        action: :build,
        authorize?: false
      )

    deployment =
      Ash.create!(
        Deployment,
        %{
          owner_ref: world.actor.owner_ref,
          environment_ref: world.target.id,
          artifact_ref: artifact.id,
          tier: :restart,
          tier_reason: "the diff touches configuration"
        },
        action: :admit,
        authorize?: false
      )

    Enum.reduce(path, deployment, fn state, acc ->
      Ash.update!(acc, %{to: state}, action: :advance, authorize?: false)
    end)
  end

  defp building_run do
    world = world()
    serving = deployment(world, [:proving, :building, :migrating, :applying, :smoking, :live])
    {%{deployment: deployment(world, [:proving, :building]), world: world}, serving}
  end

  defp answering(answers) do
    {:ok, agent} = Agent.start_link(fn -> answers end)

    Phases.bind_start(fn _target ->
      Agent.get_and_update(agent, fn
        [answer | rest] -> {answer, rest}
        [] -> {@full, []}
      end)
    end)
  end

  defp reload(deployment), do: Ash.get!(Deployment, deployment.id, authorize?: false)

  @tag scenario: "sandbox/FR-321/S1"
  test "room that appears while waiting lets the build go on" do
    {run, serving} = building_run()
    answering([@full, @full, {:ok, :record}])

    assert {:ok, :record, run} = Phases.started_with_room(run)

    assert run.deployment.state == :building

    assert {:ok, waited, _} =
             DateTime.from_iso8601(run.deployment.phase_times["awaiting_capacity"])

    assert {:ok, built, _} = DateTime.from_iso8601(run.deployment.phase_times["building"])
    assert DateTime.compare(waited, built) != :gt
    assert reload(serving).state == :live
  end

  @tag scenario: "sandbox/FR-321/S2"
  test "no room by the deadline fails the build with no_capacity" do
    {run, serving} = building_run()
    answering([])

    assert {:error, {:build, output}, run} = Phases.build(run)
    assert output =~ "no_capacity"
    assert run.deployment.state == :awaiting_capacity
    assert reload(serving).state == :live
  end

  @tag scenario: "sandbox/FR-321/S3"
  test "a cancel while waiting ends the deployment cancelled, with no retry after it" do
    {run, serving} = building_run()
    test = self()

    Phases.bind_start(fn _target ->
      send(test, :tried)

      if Process.get(:tried) do
        Ash.update!(reload(run.deployment), %{to: :cancelled},
          action: :advance,
          authorize?: false
        )
      end

      Process.put(:tried, true)
      @full
    end)

    assert {:error, :cancelled, run} = Phases.started_with_room(run)

    assert run.deployment.state == :cancelled
    assert_received :tried
    assert_received :tried
    refute_received :tried
    assert reload(serving).state == :live
  end

  @tag scenario: "sandbox/FR-321/S3"
  test "a cancel that lands while room is being taken stays cancelled" do
    {run, serving} = building_run()

    Phases.bind_start(fn _target ->
      if Process.get(:tried) do
        Ash.update!(reload(run.deployment), %{to: :cancelled},
          action: :advance,
          authorize?: false
        )

        {:ok, :record}
      else
        Process.put(:tried, true)
        @full
      end
    end)

    assert {:error, _refused, run} =
             ExUnit.CaptureLog.with_log(fn -> Phases.started_with_room(run) end) |> elem(0)

    assert run.deployment.state == :cancelled
    assert reload(run.deployment).state == :cancelled
    assert reload(serving).state == :live
  end

  @tag scenario: "sandbox/FR-321/S1"
  test "a build resumed while awaiting room keeps waiting and goes on" do
    world = world()

    run = %{
      deployment: deployment(world, [:proving, :building, :awaiting_capacity]),
      world: world
    }

    answering([@full, {:ok, :record}])

    assert {:ok, :record, run} = Phases.started_with_room(run)
    assert run.deployment.state == :building
  end

  test "a build resumed past its deadline fails without another wait" do
    world = world()

    run = %{
      deployment: deployment(world, [:proving, :building, :awaiting_capacity]),
      world: world
    }

    long_ago = DateTime.utc_now() |> DateTime.add(-1, :hour) |> DateTime.to_iso8601()
    run = put_in(run.deployment.phase_times["awaiting_capacity"], long_ago)
    answering([])

    assert {:error, {:sandbox_unavailable, :no_capacity}, run} = Phases.started_with_room(run)
    assert run.deployment.state == :awaiting_capacity
  end

  test "any other unavailable reason fails without waiting" do
    {run, _serving} = building_run()
    answering([{:error, {:sandbox_unavailable, :template_missing}}, {:ok, :record}])

    assert {:error, {:sandbox_unavailable, :template_missing}, run} =
             Phases.started_with_room(run)

    assert run.deployment.state == :building
  end

  @tag subject: "Lagrange.Hosting.Publish.Phases#started_with_room"
  property "the build goes on iff room appears before the deadline, and serving stays live" do
    check all(answers <- list_of(member_of([:full, :room]), max_length: 8), max_runs: 12) do
      {run, serving} = building_run()
      answering(Enum.map(answers, &if(&1 == :room, do: {:ok, :record}, else: @full)))

      case Phases.started_with_room(run) do
        {:ok, :record, run} ->
          assert :room in answers
          assert run.deployment.state == :building

        {:error, {:sandbox_unavailable, :no_capacity}, run} ->
          refute :room in answers
          assert run.deployment.state == :awaiting_capacity
      end

      assert reload(serving).state == :live
    end
  end
end
