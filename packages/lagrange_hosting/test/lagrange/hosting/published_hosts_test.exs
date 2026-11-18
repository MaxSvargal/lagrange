defmodule Lagrange.Hosting.PublishedHostsTest do
  @moduledoc """
  `deployment/FR-311/S1`: the hosts a deploy probes are the attached ones whose latest
  deployment went live, and a wake starts a failed sandbox only.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Hosting.Artifact
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.PublishedHosts
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @to_live [:proving, :building, :migrating, :applying, :smoking, :live]

  @tag scenario: "deployment/FR-311/S1"
  test "an environment whose latest deployment failed is left out" do
    tenant = Tenancy.active_tenant()

    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "published"},
        action: :create,
        authorize?: false
      )

    live = environment(tenant, project, [@to_live])
    failed = environment(tenant, project, [@to_live, [:failed]])
    never = environment(tenant, project, [])
    released = attach(tenant, live.environment)
    Ash.update!(released, %{}, action: :detach, authorize?: false)

    hostnames = PublishedHosts.hostnames()

    assert live.hostname in hostnames
    refute released.hostname in hostnames
    refute failed.hostname in hostnames
    refute never.hostname in hostnames
  end

  @tag subject: "Lagrange.Hosting.PublishedHosts.wake/1"
  test "a wake requests a start for a failed sandbox and not for a stopped one" do
    stack = Mechanism.install(:healthy, stack: :recording)
    tenant = Tenancy.active_tenant()

    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "waking"},
        action: :create,
        authorize?: false
      )

    failed = environment(tenant, project, [])
    stopped = environment(tenant, project, [])

    tenant
    |> sandbox(failed.environment, stack)
    |> Ash.update!(%{reason: :mechanism_error}, action: :mark_failed, authorize?: false)

    Mechanism.set_status(sandbox(tenant, stopped.environment, stack), :stopped)

    assert PublishedHosts.wake([failed.hostname, stopped.hostname, "nobody.example.com"]) ==
             [failed.hostname]

    assert [%{args: %{"environment_id" => id}}] = all_enqueued(worker: ColdStartWorker)
    assert id == failed.environment.id
  end

  defp sandbox(tenant, environment, stack) do
    Ash.create!(
      SandboxRecord,
      %{
        id: Ash.UUID.generate(),
        owner_ref: tenant.id,
        template_ref: environment.template_name,
        environment_ref: to_string(environment.id),
        mechanism: stack
      },
      action: :provision,
      authorize?: false
    )
  end

  defp environment(tenant, project, deployments) do
    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "env-#{System.unique_integer([:positive])}",
          target_stack: :elixir,
          template_name: "elixir",
          purpose: :production
        },
        action: :create,
        authorize?: false
      )

    %{hostname: hostname} = attach(tenant, environment)
    for path <- deployments, do: deploy(tenant, project, environment, path)
    %{hostname: hostname, environment: environment}
  end

  defp attach(tenant, environment) do
    hostname = "published-#{System.unique_integer([:positive])}.example.com"

    Ash.create!(
      DomainRegistration,
      %{hostname: hostname, kind: :derived, environment_id: environment.id, tenant_id: tenant.id},
      action: :attach,
      authorize?: false
    )
  end

  defp deploy(tenant, project, environment, path) do
    commit = 20 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)

    artifact =
      Ash.create!(
        Artifact,
        %{
          owner_ref: tenant.id,
          project_ref: project.id,
          source_environment_ref: environment.id,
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
          owner_ref: tenant.id,
          environment_ref: environment.id,
          artifact_ref: artifact.id,
          tier: :restart,
          tier_reason: "a test deployment"
        },
        action: :admit,
        authorize?: false
      )

    Enum.reduce(path, deployment, fn state, acc ->
      Ash.update!(acc, %{to: state}, action: :advance, authorize?: false)
    end)
  end
end
