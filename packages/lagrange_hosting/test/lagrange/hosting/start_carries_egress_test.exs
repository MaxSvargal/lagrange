defmodule Lagrange.Hosting.StartCarriesEgressTest do
  @moduledoc """
  A sandbox started again, after a stop or an eviction, launches with its
  environment's allowlist and its project's grants, as a provision does.
  """
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Lifecycle
  alias Lagrange.Hosting.NetworkGrant
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  setup do
    stack = Mechanism.install(:healthy, stack: :egress_start)

    with_config(:lagrange_hosting, [
      {Placements,
       mechanisms: [Mechanism],
       pressure_limit: nil,
       launch_limit: nil,
       local_memory_mb: 2048,
       admission_wait_ms: 0}
    ])

    capture_log(fn -> :ok = Placements.register_local() end)
    {:ok, stack: stack}
  end

  test "a start hands the mechanism the project's grants", ctx do
    tenant = Tenancy.active_tenant()

    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "site"},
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

    NetworkGrant
    |> Ash.Changeset.for_create(
      :grant,
      %{kind: :host, host: "repo.hex.pm", port: 443, source: :build, project_ref: project.id},
      authorize?: false
    )
    |> Ash.create!()

    record =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: environment.owner_ref,
          environment_ref: environment.id,
          template_ref: "conformance-template",
          mechanism: ctx.stack,
          memory_limit_mb: 512
        },
        authorize?: false
      )
      |> Ash.create!()

    assert {:ok, %{state: :running}} = Lifecycle.start_sandbox(record)

    assert %ExSandbox.Sandbox{context: %{network_allowlist: [_ | _] = allowed}} =
             Mechanism.last(:start)

    assert inspect(allowed) =~ "repo.hex.pm"
  end
end
