defmodule Lagrange.Tenancy.ExportTest do
  @moduledoc """
  An organization's export (`tenancy/FR-031`) and the purge's wait for it
  (`tenancy/FR-032`), against real storage.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import ExUnit.CaptureLog
  import Lagrange.Platform.TestSupport.Helpers, only: [flush: 0, mailbox: 0]

  require Ash.Query

  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Storage.Objects
  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Export
  alias Lagrange.Tenancy.ExportDownload
  alias Lagrange.Tenancy.ExportRun
  alias Lagrange.Tenancy.Workers.ExportTenant
  alias Lagrange.Tenancy.Workers.PurgeTenant

  defmodule FlakyStore do
    @moduledoc "Stores an export's files as Storage does, failing past `:fail_after` stores."
    def put_export(tenant_id, export_id, name, path) do
      send(self(), {:put_export, name})
      stored = Process.get(:stored, 0)
      Process.put(:stored, stored + 1)

      case Process.get(:fail_after) do
        limit when is_integer(limit) and stored >= limit -> {:error, :store_down}
        _ -> Lagrange.Storage.TenantLifecycle.put_export(tenant_id, export_id, name, path)
      end
    end
  end

  defmodule GoneObject do
    @moduledoc "Names a stored object the store does not hold."
    def export_objects(tenant_id), do: {:ok, ["#{tenant_id}/gone/1"]}
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup do
    {tenant, _scope} = Generators.Tenancy.tenant_with_scope()
    {user, _password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, tenant)
    token(tenant, user, "a-only")

    {other, _other_scope} = Generators.Tenancy.tenant_with_scope()
    {other_user, _password} = Generators.Accounts.confirmed_user()
    token(other, other_user, "b-only")

    on_exit(fn -> Objects.delete_prefix(tenant.id) end)
    flush()
    %{tenant: tenant, user: user, admin: Generators.Accounts.platform_admin()}
  end

  defp token(tenant, user, name) do
    Ash.Seed.seed!(Lagrange.Accounts.ApiToken, %{
      tenant_id: tenant.id,
      user_id: user.id,
      name: name,
      prefix: "lgr_#{name}",
      secret_hash: :crypto.hash(:sha256, "secret of " <> name)
    })
  end

  def handle_telemetry(event, _measurements, metadata, pid),
    do: send(pid, {:telemetry, event, metadata})

  defp participants(extra) do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, [
      {Lagrange.Tenancy.Lifecycle,
       participants:
         [
           Lagrange.Billing.TenantLifecycle,
           Lagrange.Accounts.TenantLifecycle,
           Lagrange.Metering.TenantLifecycle
         ] ++
           extra ++ [Lagrange.Storage.TenantLifecycle]}
    ])
  end

  defp queue(tenant) do
    run =
      Ash.create!(ExportRun, %{tenant_id: tenant.id}, action: :before_purge, authorize?: false)

    on_exit(fn -> Objects.delete_export(run.tenant_id, run.id) end)
    run
  end

  defp archive(run, dir) do
    path = Path.join(dir, "#{System.unique_integer([:positive])}.zip")

    assert :ok =
             Lagrange.Storage.TenantLifecycle.get_export(
               run.tenant_id,
               run.id,
               "archive.zip",
               path
             )

    {:ok, files} = :zip.unzip(String.to_charlist(path), [:memory])
    Map.new(files, fn {name, body} -> {to_string(name), body} end)
  end

  defp lines(body), do: body |> String.split("\n", trim: true) |> Enum.map(&Jason.decode!/1)

  defp count(table, key, tenant_id) do
    %{rows: [[count]]} =
      TestRepo.query!(~s{SELECT count(*) FROM "#{table}" WHERE "#{key}"::text = $1}, [tenant_id])

    count
  end

  defp backdate(run, interval) do
    TestRepo.query!(
      "UPDATE tenant_export_runs SET inserted_at = inserted_at - $2::text::interval WHERE id = $1",
      [Ecto.UUID.dump!(run.id), interval]
    )
  end

  defp reload(run), do: Ash.get!(ExportRun, run.id, authorize?: false)

  defp runs(tenant) do
    ExportRun |> Ash.Query.filter(tenant_id == ^tenant.id) |> Ash.read!(authorize?: false)
  end

  describe "the archive" do
    @tag subject: "tenancy/FR-031/S1"
    test "has one JSONL file per resource the purge removes, with the manifest counting its rows",
         %{tenant: tenant, tmp_dir: tmp_dir} do
      run = queue(tenant)
      assert :ok = Export.run(run.id)

      files = archive(run, tmp_dir)
      {exported, skipped} = Export.parts()
      tables = for {resource, _key} <- exported, do: AshPostgres.DataLayer.Info.table(resource)

      assert Enum.sort(Map.keys(files)) ==
               Enum.sort(["manifest.json" | Enum.map(tables, &"#{&1}.jsonl")])

      assert skipped == %{}

      manifest = Jason.decode!(files["manifest.json"])

      for {resource, key} <- exported, table = AshPostgres.DataLayer.Info.table(resource) do
        rows = count(table, key, tenant.id)

        assert manifest["resources"][table] == rows,
               "#{table}: manifest says #{manifest["resources"][table]}, the table holds #{rows}"

        assert length(lines(files["#{table}.jsonl"])) == rows
      end

      assert [%{"name" => "a-only"}] = lines(files["api_tokens.jsonl"])
      assert manifest["resources"]["memberships"] == 1
      refute Map.has_key?(files, "tenant_notes.jsonl"), "a kept table was exported"

      assert %{state: :finished, link_expires_at: %DateTime{}, expires_at: %DateTime{}} =
               reload(run)
    end

    @tag subject: "tenancy/FR-031/S1/rows-keyed-by-parent"
    test "carries every row of a resource keyed by its parent rather than an id, past one batch",
         %{tenant: tenant, user: user, tmp_dir: tmp_dir} do
      TestRepo.query!(
        """
        WITH tokens AS (
          INSERT INTO api_tokens (tenant_id, user_id, name, prefix, secret_hash)
          SELECT $1::uuid, $2::uuid, 'counted-' || n, 'lgr_counted-' || n,
                 sha256(convert_to('counted ' || n, 'UTF8'))
          FROM generate_series(1, 501) AS n
          RETURNING id, tenant_id
        )
        INSERT INTO test_token_counters (api_token_id, tenant_id, uses)
        SELECT id, tenant_id, 1 FROM tokens
        """,
        [Ecto.UUID.dump!(tenant.id), Ecto.UUID.dump!(user.id)]
      )

      run = queue(tenant)
      assert :ok = Export.run(run.id)

      files = archive(run, tmp_dir)
      counters = lines(files["test_token_counters.jsonl"])
      assert length(counters) == 501
      assert counters |> Enum.map(& &1["api_token_id"]) |> Enum.uniq() |> length() == 501
      assert Jason.decode!(files["manifest.json"])["resources"]["test_token_counters"] == 501
    end

    @tag subject: "tenancy/FR-031/S1/no-other-organization"
    test "holds none of another organization's rows", %{tenant: tenant, tmp_dir: tmp_dir} do
      run = queue(tenant)
      assert :ok = Export.run(run.id)

      for {name, body} <- archive(run, tmp_dir) do
        refute body =~ "b-only", "#{name} holds another organization's row"
      end
    end

    @tag subject: "tenancy/FR-031/S2"
    test "leaves out every attribute marked sensitive", %{tenant: tenant, tmp_dir: tmp_dir} do
      run = queue(tenant)
      assert :ok = Export.run(run.id)

      assert [token] = lines(archive(run, tmp_dir)["api_tokens.jsonl"])
      assert token["prefix"] == "lgr_a-only"
      refute Map.has_key?(token, "secret_hash")
    end

    @tag subject: "tenancy/FR-031/S3"
    test "lists a missing stored object and copies the present ones", %{
      tenant: tenant,
      tmp_dir: tmp_dir
    } do
      :ok = Objects.put("#{tenant.id}/files/a.txt", "present", "text/plain")
      participants([GoneObject])
      run = queue(tenant)

      log = capture_log(fn -> assert :ok = Export.run(run.id) end)

      files = archive(run, tmp_dir)
      manifest = Jason.decode!(files["manifest.json"])
      assert manifest["missing_objects"] == ["#{tenant.id}/gone/1"]
      assert manifest["objects"] == 1
      assert files["objects/files/a.txt"] == "present"
      assert log =~ "a stored object is missing"
      assert reload(run).state == :finished
    end

    @tag subject: "tenancy/FR-031/S4"
    test "a retry after two parts continues from the third, and each part is in the archive once",
         %{tenant: tenant, tmp_dir: tmp_dir} do
      participants([FlakyStore])
      run = queue(tenant)
      Process.put(:fail_after, 2)

      assert {:error, :store_down} = Export.run(run.id)
      assert [first, second] = reload(run).done
      assert_received {:put_export, _}
      assert_received {:put_export, _}
      assert_received {:put_export, _}
      flush_puts()

      Process.delete(:fail_after)
      assert :ok = Export.run(run.id)

      rewritten = flush_puts()
      refute "#{first}.jsonl" in rewritten
      refute "#{second}.jsonl" in rewritten
      assert "archive.zip" in rewritten

      {:ok, names} =
        Lagrange.Storage.TenantLifecycle.get_export(
          run.tenant_id,
          run.id,
          "archive.zip",
          tmp(run, tmp_dir)
        )
        |> then(fn :ok -> :zip.list_dir(String.to_charlist(tmp(run, tmp_dir))) end)

      names = for {:zip_file, name, _, _, _, _} <- names, do: to_string(name)
      assert names == Enum.uniq(names)
      assert "#{first}.jsonl" in names and "#{second}.jsonl" in names
    end
  end

  defp tmp(run, dir), do: Path.join(dir, "#{run.id}.zip")

  defp flush_puts(acc \\ []) do
    receive do
      {:put_export, name} -> flush_puts([name | acc])
    after
      0 -> acc
    end
  end

  describe "the owner's request" do
    @tag subject: "tenancy/FR-031/S5"
    test "is refused while an export runs, then within 24 hours, naming why", %{tenant: tenant} do
      assert {:ok, run} = Tenancy.request_export(tenant.id, authorize?: false)
      assert_enqueued(worker: ExportTenant, args: %{"export_id" => run.id})

      assert {:error, error} = Tenancy.request_export(tenant.id, authorize?: false)
      assert Exception.message(error) =~ "export #{run.id} is still running"

      Ash.update!(run, %{failure: "probe"}, action: :fail, authorize?: false)
      next = run.inserted_at |> DateTime.add(24 * 60 * 60, :second) |> DateTime.to_iso8601()

      assert {:error, error} = Tenancy.request_export(tenant.id, authorize?: false)
      assert Exception.message(error) =~ "the next may be requested at #{next}"

      backdate(run, "25 hours")
      assert {:ok, _again} = Tenancy.request_export(tenant.id, authorize?: false)
    end

    @tag subject: "tenancy/FR-031/S5/download-once-audited"
    test "mails the members a link that downloads the archive once audited, and refuses it once expired",
         %{tenant: tenant, user: user} do
      assert {:ok, run} = Tenancy.request_export(tenant.id, authorize?: false)
      on_exit(fn -> Objects.delete_export(tenant.id, run.id) end)
      assert run.recipients == [to_string(user.email)]
      assert :ok = perform_job(ExportTenant, %{"export_id" => run.id})

      assert [email] = Enum.filter(mailbox(), &(&1.subject =~ "data export"))
      assert [{_name, address}] = email.to
      assert address == to_string(user.email)
      [_, token] = Regex.run(~r{http://localhost:4200/exports/(\S+)}, email.text_body)

      assert {:ok, url} = Tenancy.download_export(token, actor: user, ip: "203.0.113.7")

      assert %{status: 200, body: <<"PK", _::binary>>} =
               Req.get!(url, retry: false, decode_body: false)

      assert [%{user_id: user_id, ip: "203.0.113.7"}] =
               ExportDownload
               |> Ash.Query.filter(export_id == ^run.id)
               |> Ash.read!(authorize?: false)

      assert user_id == user.id
      assert {:error, :not_found} = Tenancy.download_export("not-a-token")

      TestRepo.query!(
        "UPDATE tenant_export_runs SET link_expires_at = now() - interval '1 second' WHERE id = $1",
        [Ecto.UUID.dump!(run.id)]
      )

      assert {:error, :expired} = Tenancy.download_export(token)
    end

    @tag subject: "tenancy/FR-031/download-is-the-owners"
    test "only an address it was mailed to or a member downloads; each other is refused and unrecorded",
         %{tenant: tenant, user: user} do
      assert {:ok, run} = Tenancy.request_export(tenant.id, authorize?: false)
      on_exit(fn -> Objects.delete_export(tenant.id, run.id) end)
      assert :ok = perform_job(ExportTenant, %{"export_id" => run.id})
      [email] = Enum.filter(mailbox(), &(&1.subject =~ "data export"))
      [_, token] = Regex.run(~r{/exports/(\S+)}, email.text_body)

      {stranger, _} = Generators.Accounts.confirmed_user()
      {unconfirmed, _} = Generators.Accounts.user(email: "un#{user.email}")
      {joined_later, _} = Generators.Accounts.confirmed_user()
      {mailed_only, _} = Generators.Accounts.confirmed_user()
      Generators.Accounts.membership(joined_later, tenant)
      Ash.Seed.update!(run, %{recipients: [String.upcase(to_string(mailed_only.email))]})

      assert {:error, :signed_out} = Tenancy.download_export(token)
      assert {:error, :refused} = Tenancy.download_export(token, actor: stranger)
      assert {:error, :refused} = Tenancy.download_export(token, actor: unconfirmed)

      assert [] =
               ExportDownload
               |> Ash.Query.filter(export_id == ^run.id)
               |> Ash.read!(authorize?: false)

      assert {:ok, _} = Tenancy.download_export(token, actor: joined_later)
      assert {:ok, _} = Tenancy.download_export(token, actor: mailed_only)
    end

    @tag subject: "Lagrange.Tenancy.Export/removes-archive-past-7-days"
    test "an archive past its 7 days is removed from storage and marked", %{
      tenant: tenant,
      tmp_dir: tmp_dir
    } do
      run = queue(tenant)
      assert :ok = Export.run(run.id)

      TestRepo.query!(
        "UPDATE tenant_export_runs SET expires_at = now() - interval '1 second' WHERE id = $1",
        [Ecto.UUID.dump!(run.id)]
      )

      assert :ok = perform_job(Lagrange.Tenancy.Workers.ExpireExports, %{})
      assert %DateTime{} = reload(run).archive_removed_at

      assert :missing =
               Lagrange.Storage.TenantLifecycle.get_export(
                 run.tenant_id,
                 run.id,
                 "archive.zip",
                 tmp(run, tmp_dir)
               )
    end
  end

  describe "before the purge" do
    setup %{tenant: tenant, admin: admin} do
      TestRepo.query!("CREATE TABLE IF NOT EXISTS sandbox_availability_backfill (owner_ref text)")
      {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)
      :ok = Tenancy.finalize_offboarding(tenant, actor: admin)
      assert [run] = runs(tenant)
      on_exit(fn -> Objects.delete_export(tenant.id, run.id) end)
      %{run: run}
    end

    @tag subject: "tenancy/FR-032/S1"
    test "finalizing queues the export to the members, and the purge removes nothing until it finishes",
         %{tenant: tenant, user: user, run: run, tmp_dir: tmp_dir} do
      assert %{trigger: :before_purge, state: :pending} = run
      assert run.recipients == [to_string(user.email)]
      assert_enqueued(worker: ExportTenant, args: %{"export_id" => run.id})

      args = %{"tenant_id" => tenant.id, "pass" => 1}
      assert {:snooze, 60} = perform_job(PurgeTenant, args)
      assert count("api_tokens", "tenant_id", tenant.id) == 1

      assert :ok = perform_job(ExportTenant, %{"export_id" => run.id})
      assert [%{"name" => "a-only"}] = lines(archive(run, tmp_dir)["api_tokens.jsonl"])

      assert :ok = perform_job(PurgeTenant, args)
      assert count("api_tokens", "tenant_id", tenant.id) == 0
      assert Map.has_key?(archive(run, tmp_dir), "manifest.json"), "the purge removed the archive"
    end

    @tag subject: "tenancy/FR-032/S2"
    test "an export failing past its attempts is recorded and alerted, and the purge then runs",
         %{tenant: tenant, run: run} do
      participants([FlakyStore])
      Process.put(:fail_after, 0)
      ref = make_ref()

      :telemetry.attach(
        ref,
        [:lagrange, :tenancy, :export_failed],
        &__MODULE__.handle_telemetry/4,
        self()
      )

      on_exit(fn -> :telemetry.detach(ref) end)

      args = %{"tenant_id" => tenant.id, "pass" => 1}

      assert {:error, :store_down} =
               perform_job(ExportTenant, %{"export_id" => run.id}, attempt: 1)

      assert reload(run).state == :running
      assert {:snooze, 60} = perform_job(PurgeTenant, args)
      assert count("api_tokens", "tenant_id", tenant.id) == 1, "a failed export removed rows"
      refute_received {:telemetry, _, _}

      log =
        capture_log(fn ->
          assert {:error, :store_down} =
                   perform_job(ExportTenant, %{"export_id" => run.id},
                     attempt: 5,
                     max_attempts: 5
                   )
        end)

      assert %{state: :failed, failure: ":store_down"} = reload(run)
      assert log =~ "tenant export failed"
      assert_received {:telemetry, [:lagrange, :tenancy, :export_failed], %{export_id: export_id}}
      assert export_id == run.id

      assert :ok = perform_job(PurgeTenant, args)
      assert count("api_tokens", "tenant_id", tenant.id) == 0
    end

    @tag subject: "tenancy/FR-032/S2/running-past-window"
    test "an export still running past the window is failed and the purge runs", %{
      tenant: tenant,
      run: run
    } do
      backdate(run, "7 hours")

      capture_log(fn ->
        assert :ok = perform_job(PurgeTenant, %{"tenant_id" => tenant.id, "pass" => 1})
      end)

      assert %{state: :failed, failure: "did not finish within" <> _} = reload(run)
      assert count("api_tokens", "tenant_id", tenant.id) == 0
    end
  end
end
