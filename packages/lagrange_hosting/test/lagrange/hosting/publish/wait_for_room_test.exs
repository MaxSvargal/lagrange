defmodule Lagrange.Hosting.Publish.WaitForRoomTest do
  @moduledoc """
  A deploy's build short of room on the host waits for it, the deployment
  row saying so, and goes on once its sandbox starts, instead of rolling back
  at once.
  """
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Artifact
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Lifecycle
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Publish.Phases
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias LagrangeTestKit.Within

  @mb 512

  setup do
    stack = Mechanism.install(:healthy, stack: :waiting_build)

    with_config(:lagrange_hosting, [
      {Placements,
       mechanisms: [Mechanism],
       pressure_limit: nil,
       launch_limit: nil,
       local_memory_mb: @mb,
       admission_wait_ms: 10_000}
    ])

    capture_log(fn -> :ok = Placements.register_local() end)
    {:ok, stack: stack}
  end

  @tag scenario: ["sandbox/FR-324/S1", "sandbox/FR-324/S2"]
  test "the build waits, its row says so, and it goes on once room frees", ctx do
    occupant = record(ctx, environment(), :starting)
    {:ok, _} = Placements.place(Mechanism, sandbox(occupant))
    environment = environment()
    target = record(ctx, environment, :stopped)
    Mechanism.set_status(target, :stopped)
    deployment = deployment(environment)

    build = Task.async(fn -> Phases.started_sandbox(environment, deployment: deployment) end)

    # The row's mark emits no event, so the wait is the kit's bounded one.
    waiting =
      Within.until(fn -> reload(deployment).wait_detail end,
        timeout: 5_000,
        label: "the deployment's wait detail"
      )

    assert waiting =~ "waiting for room on the host"
    assert %DateTime{} = reload(deployment).waiting_since
    assert reload(deployment).state == :building

    :ok = Placements.release(Mechanism, occupant.id, @mb)

    assert {:ok, %{state: :running}} =
             SandboxRecord |> Ash.get!(target.id, authorize?: false) |> Lifecycle.start_sandbox()

    assert {:ok, %SandboxRecord{state: :running}} = Task.await(build, 15_000)
    assert %{waiting_since: nil, wait_detail: nil} = reload(deployment)
  end

  @tag scenario: "sandbox/FR-321/S1/build-start-answers-no-room"
  test "the build phase's start answers no room at once, leaving the wait to awaiting_capacity",
       ctx do
    occupant = record(ctx, environment(), :starting)
    {:ok, _} = Placements.place(Mechanism, sandbox(occupant))
    environment = environment()
    target = record(ctx, environment, :stopped)
    Mechanism.set_status(target, :stopped)
    deployment = deployment(environment)

    {elapsed_us, result} =
      :timer.tc(fn -> Phases.started_sandbox(environment, deployment: deployment, wait_ms: 0) end)

    assert result == {:error, :no_capacity}
    assert elapsed_us < 2_000_000
    assert %{waiting_since: nil, wait_detail: nil} = reload(deployment)
  end

  defp record(ctx, environment, state) do
    provisioned =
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

    case state do
      :starting -> Ash.update!(provisioned, %{}, action: :mark_starting, authorize?: false)
      :stopped -> Ash.update!(provisioned, %{}, action: :mark_stopped, authorize?: false)
    end
  end

  defp sandbox(record) do
    %ExSandbox.Sandbox{
      id: record.id,
      owner_ref: record.owner_ref,
      template_ref: "conformance-template",
      memory_limit_mb: @mb
    }
  end

  defp environment do
    owner_ref = Ash.UUID.generate()

    project =
      Ash.create!(Project, %{owner_ref: owner_ref, name: "waits"},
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

  defp deployment(environment) do
    commit = 20 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)

    artifact =
      Ash.create!(
        Artifact,
        %{
          owner_ref: environment.owner_ref,
          project_ref: environment.project_id,
          source_environment_ref: environment.id,
          commit_sha: commit,
          tree_sha: "t" <> commit,
          migration_versions: []
        },
        action: :build,
        authorize?: false
      )

    Ash.create!(
      Deployment,
      %{
        owner_ref: environment.owner_ref,
        environment_ref: environment.id,
        artifact_ref: artifact.id,
        tier: :restart,
        tier_reason: "the diff touches configuration"
      },
      action: :admit,
      authorize?: false
    )
    |> Ash.update!(%{to: :proving}, action: :advance, authorize?: false)
    |> Ash.update!(%{to: :building}, action: :advance, authorize?: false)
  end

  defp reload(deployment), do: Ash.get!(Deployment, deployment.id, authorize?: false)
end
