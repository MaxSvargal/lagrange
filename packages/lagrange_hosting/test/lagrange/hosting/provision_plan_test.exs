defmodule Lagrange.Hosting.ProvisionPlanTest do
  @moduledoc """
  The provision saga's refusals that create no Postgres cluster object
  (`FR-011`, `FR-025`): an unknown stack, and how a refusal is classified.
  `Axonn.Hosting.ProvisionTest` applies the saga against the cluster.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- a refused provision leaves no registry row

  alias Lagrange.Hosting.Provision
  alias Lagrange.Hosting.Workers.ColdStartWorker

  require Ash.Query

  @tag subject: "Lagrange.Hosting.Provision/fails-without-leaving-registry-row"
  test "an unknown stack fails without leaving a registry row" do
    env = %{
      id: Ash.UUID.generate(),
      project_id: Ash.UUID.generate(),
      owner_ref: "owner-#{System.unique_integer([:positive])}",
      target_stack: :no_such_stack,
      template_name: "conformance-template",
      cpu_limit: 500,
      memory_limit_mb: 128,
      disk_quota_mb: 256
    }

    assert {:error, _} = Provision.run(env)

    rows =
      Lagrange.Hosting.SandboxRecord
      |> Ash.Query.filter(environment_ref == ^to_string(env.id))
      |> Ash.read!(authorize?: false)

    assert rows == []
  end

  @tag subject: "Lagrange.Hosting.Provision/refused-entry-classified-shape-words"
  test "🔒 a refused entry is classified by shape, not by the words in it" do
    for word <- ["timeout", "template_missing", "resource_cap"] do
      entry = "#{word}.example.com:443"
      reason = {:network_allowlist_refused, {:refused_entries, [{entry, :host_alias}]}}

      assert {:mechanism_error, detail} = Provision.classify(reason),
             "#{entry} was classified by its text rather than its shape"

      assert detail =~ entry,
             "the detail dropped the entry it refused: #{detail}"
    end
  end

  @tag subject: "Lagrange.Hosting.Provision/refused-host-capability-host-cause"
  test "a host capability the mechanism cannot use is the host's cause, with its detail" do
    refusal =
      {:capability_unavailable,
       [
         %ExSandbox.Capability{
           name: :filesystem_confinement,
           available?: false,
           detail: "bubblewrap is present but cannot create a namespace"
         }
       ]}

    for reason <- [refusal, {:error, refusal}, inspect(refusal)] do
      {cause, detail} = Provision.classify(reason)

      assert cause in ColdStartWorker.host_causes(),
             "#{inspect(reason)} was filed under #{cause}, a tenant's cause"

      assert detail =~ "bubblewrap is present but cannot create a namespace"
    end
  end

  @tag subject: "Lagrange.Hosting.Provision/tenant-cap-tenant-no-room-host"
  test "the tenant's own cap stays the tenant's, and no room on the host is the host's" do
    assert {:resource_cap, _detail} = Provision.classify(:resource_cap)
    refute :resource_cap in ColdStartWorker.host_causes()

    assert {cause, ":no_capacity"} = Provision.classify(:no_capacity)
    assert cause in ColdStartWorker.host_causes()
  end
end
