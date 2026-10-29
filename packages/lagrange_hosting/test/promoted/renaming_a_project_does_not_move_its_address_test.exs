defmodule Lagrange.Hosting.Promoted.RenamingAProjectDoesNotMoveItsAddressTest do
  @moduledoc """
  `routing/FR-040/S2`: a rename leaves a project's label and every hostname
  derived from it. The registrations are read back from the table after the
  rename.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Routing.Allocate
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.Label

  @moduletag scenario: "routing/FR-040/S2"

  @base "example.test"

  test "a rename leaves the label and every hostname where they were" do
    tenant_id = Ash.UUID.generate()

    project =
      Ash.create!(Project, %{owner_ref: tenant_id, name: "Sunny Harbor"},
        action: :create,
        authorize?: false
      )

    assert {:ok, label} =
             Allocate.allocate(%{id: project.id, name: project.name, tenant_id: tenant_id})

    production = environment(project)
    preview = environment(project)

    hostnames = %{
      production.id => Label.qualify(label, :production) <> "." <> @base,
      preview.id => Label.qualify_development(label, preview.id) <> "." <> @base
    }

    for {environment_id, hostname} <- hostnames do
      Ash.create!(
        DomainRegistration,
        %{
          hostname: hostname,
          kind: :derived,
          environment_id: environment_id,
          tenant_id: tenant_id
        },
        action: :attach,
        authorize?: false
      )
    end

    renamed = Lagrange.Hosting.rename_project!(project, "Quiet Meadow", authorize?: false)
    assert renamed.name == "Quiet Meadow"

    assert {:ok, %{label: ^label}} =
             Lagrange.Hosting.Routing.project_label(project.id, authorize?: false)

    assert {:ok, ^label} =
             Allocate.allocate(%{id: project.id, name: renamed.name, tenant_id: tenant_id})

    for {environment_id, hostname} <- hostnames do
      assert [^hostname] = derived_hostnames(environment_id)
    end
  end

  defp environment(project) do
    Ash.create!(
      Environment,
      %{
        project_id: project.id,
        name: "env-#{System.unique_integer([:positive])}",
        target_stack: :elixir,
        template_name: "elixir",
        idle_timeout_seconds: 300,
        network_allowlist: nil
      },
      action: :create,
      authorize?: false
    )
  end

  defp derived_hostnames(environment_id) do
    %{rows: rows} =
      Repo.query!(
        "select hostname from domain_registrations where environment_id = $1 and kind = 'derived'",
        [Ecto.UUID.dump!(environment_id)]
      )

    Enum.map(rows, fn [hostname] -> hostname end)
  end
end
