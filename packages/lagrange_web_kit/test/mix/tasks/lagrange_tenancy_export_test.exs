defmodule Lagrange.Tenancy.ExportTaskTest do
  @moduledoc """
  `mix lagrange.tenancy.export` queues an organization's export, whose job
  stores the archive (`tenancy/FR-031`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import ExUnit.CaptureLog

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Tenancy.Workers.ExportTenant
  alias Mix.Tasks.Lagrange.Tenancy.Export, as: Task

  setup do
    LagrangeTestKit.Shell.capture()
  end

  @tag subject: "Mix.Tasks.Lagrange.Tenancy.Export/queues-export-whose-job-stores-archive"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "queues an export whose job stores the archive", %{tmp_dir: tmp_dir} do
    tenant = Generators.Tenancy.active_tenant()

    Task.run([tenant.id])

    assert_received {:mix_shell, :info, ["queued export " <> rest]}
    [export_id, _] = String.split(rest, " for ")
    on_exit(fn -> Lagrange.Storage.Objects.delete_export(tenant.id, export_id) end)

    log =
      capture_log(fn -> assert :ok = perform_job(ExportTenant, %{"export_id" => export_id}) end)

    assert log =~ "no one to mail its link to"

    path = Path.join(tmp_dir, "archive.zip")

    assert :ok =
             Lagrange.Storage.TenantLifecycle.get_export(
               tenant.id,
               export_id,
               "archive.zip",
               path
             )

    assert {:ok, names} = :zip.list_dir(String.to_charlist(path))
    assert Enum.any?(names, &match?({:zip_file, ~c"manifest.json", _, _, _, _}, &1))
  end

  @tag subject: "Mix.Tasks.Lagrange.Tenancy.Export/refuses-while-export-runs"
  test "refuses while the organization's export runs" do
    tenant = Generators.Tenancy.active_tenant()
    Task.run([tenant.id])

    assert catch_exit(Task.run([tenant.id])) == {:shutdown, 1}
    assert_received {:mix_shell, :error, ["not queued: " <> message]}
    assert message =~ "is still running"
  end
end
