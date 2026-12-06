defmodule Lagrange.Hosting.StartMigrationsTest do
  @moduledoc """
  `sandbox/FR-316`: `MaterializedApp.start/1` migrates first only when the
  environment's last deployment went live and none is under way, and an
  application that answers after its migrations failed keeps serving with
  the failure on its site records.
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Hosting.ApplicationLiveness
  alias Lagrange.Hosting.Artifact
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism

  @stack :start_migrations
  @to_live [:building, :migrating, :applying, :smoking, :live]

  setup do
    Mechanism.install(:healthy, stack: @stack)
    test = self()

    Mechanism.on_execute(fn
      {"sh", ["-c", script]} ->
        send(test, {:script, script})
        nil

      _other ->
        nil
    end)

    owner_ref = Ash.UUID.generate()
    environment = environment(owner_ref)
    {:ok, owner_ref: owner_ref, environment: environment, record: record(environment)}
  end

  @tag subject: "sandbox/FR-316/S4/never-deployed"
  test "an environment never deployed starts without migrating", ctx do
    refute migrates?(ctx)
  end

  @tag subject: "sandbox/FR-316/S1/live-deployment-migrates"
  test "an environment whose last deployment went live migrates first", ctx do
    deployment(ctx, @to_live)
    assert migrates?(ctx)
  end

  @tag subject: "sandbox/FR-316/S4/deployment-under-way-or-failed"
  test "a deployment under way or one that failed starts without migrating", ctx do
    deployment(ctx, @to_live)
    under_way = deployment(ctx, [:building])
    refute migrates?(ctx)

    Ash.update!(under_way, %{to: :failed}, action: :advance, authorize?: false)
    refute migrates?(ctx)
  end

  @tag subject: "sandbox/FR-316/S2/failure-recorded"
  test "an application that answers after its migrations failed keeps serving with the failure recorded",
       ctx do
    deployment(ctx, @to_live)
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, reuseaddr: true)
    {:ok, port} = :inet.port(socket)

    record =
      Ash.update!(ctx.record, %{address: "127.0.0.1:#{port}"},
        action: :mark_running,
        authorize?: false
      )

    Mechanism.on_execute(fn
      {"sh", ["-c", script]} ->
        if script =~ "lagrange-migrate-failed",
          do: %{stdout: "** (Postgrex.Error) column missing\n"}

      _other ->
        nil
    end)

    assert :ok = ApplicationLiveness.hold(record)

    assert %{state: :running} = Ash.get!(SandboxRecord, record.id, authorize?: false)

    assert [
             %{
               result: :success,
               failure_detail: "migration_failed\n** (Postgrex.Error) column missing"
             }
           ] =
             OperationRecord
             |> Ash.Query.filter(sandbox_ref == ^record.id)
             |> Ash.read!(authorize?: false)
  end

  @tag subject: "sandbox/FR-316/S4/no-failed-migration-lookup"
  test "an application started without migrating does not look for a failed migration", ctx do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, reuseaddr: true)
    {:ok, port} = :inet.port(socket)

    record =
      Ash.update!(ctx.record, %{address: "127.0.0.1:#{port}"},
        action: :mark_running,
        authorize?: false
      )

    assert :ok = ApplicationLiveness.hold(record)

    refute Enum.any?(scripts(), &(&1 =~ "lagrange-migrate-failed"))
  end

  test "an application that answers with no failed migration writes no record", ctx do
    deployment(ctx, @to_live)

    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, reuseaddr: true)
    {:ok, port} = :inet.port(socket)

    record =
      Ash.update!(ctx.record, %{address: "127.0.0.1:#{port}"},
        action: :mark_running,
        authorize?: false
      )

    assert :ok = ApplicationLiveness.hold(record)

    assert [] =
             OperationRecord
             |> Ash.Query.filter(sandbox_ref == ^record.id)
             |> Ash.read!(authorize?: false)
  end

  defp migrates?(ctx) do
    assert :ok = MaterializedApp.start(ctx.record)
    assert [script] = Enum.filter(scripts(), &(&1 =~ "phx.server"))
    script =~ "ash.migrate"
  end

  defp scripts do
    receive do
      {:script, script} -> [script | scripts()]
    after
      0 -> []
    end
  end

  defp environment(owner_ref) do
    project =
      Ash.create!(Project, %{owner_ref: owner_ref, name: "migrating"},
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

  defp record(environment) do
    record =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "owner-#{System.unique_integer([:positive])}",
          environment_ref: environment.id,
          mechanism: @stack
        },
        action: :provision,
        authorize?: false
      )

    Mechanism.set_status(record, :running)
    Ash.update!(record, %{address: "127.0.0.1:1"}, action: :mark_running, authorize?: false)
  end

  defp deployment(ctx, path) do
    commit = 20 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)

    artifact =
      Ash.create!(
        Artifact,
        %{
          owner_ref: ctx.owner_ref,
          project_ref: ctx.environment.project_id,
          source_environment_ref: ctx.environment.id,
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
          owner_ref: ctx.owner_ref,
          environment_ref: ctx.environment.id,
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
end
