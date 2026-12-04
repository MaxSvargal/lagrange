defmodule Lagrange.Tenancy.ContentOffboardingTest do
  @moduledoc """
  Declaring `tenant_content` puts a resource into its organization's export
  and removal; `offboarding :product` keeps it out of both and keeps its row
  policy (`tenancy/FR-035`).
  """
  # Sync: app_env -- it replaces the lifecycle participants with a store for the archive.
  use Lagrange.Platform.DataCase, async: false

  import ExUnit.CaptureLog

  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.ProductOffboardedNote
  alias Lagrange.Platform.TestSupport.TokenCounter
  alias Lagrange.Tenancy.Content
  alias Lagrange.Tenancy.Export
  alias Lagrange.Tenancy.ExportRun
  alias Lagrange.Tenancy.Purge

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule DirStore do
    @moduledoc "Keeps an export's files under the test's directory."
    def export_objects(_tenant_id), do: {:ok, []}

    def put_export(_tenant_id, export_id, name, path) do
      target = Path.join([Process.get(:export_dir), export_id, name])
      File.mkdir_p!(Path.dirname(target))
      File.cp!(path, target)
      :ok
    end

    def get_export(_tenant_id, export_id, name, path) do
      source = Path.join([Process.get(:export_dir), export_id, name])

      if File.exists?(source) do
        File.cp!(source, path)
        :ok
      else
        :missing
      end
    end
  end

  setup %{tmp_dir: tmp_dir} do
    Process.put(:export_dir, tmp_dir)
    TestRepo.query!("CREATE TABLE IF NOT EXISTS sandbox_availability_backfill (owner_ref text)")

    LagrangeTestKit.Config.with_config(:lagrange_kernel, [
      {Lagrange.Tenancy.Lifecycle, participants: [DirStore]}
    ])

    %{a: Generators.Tenancy.active_tenant(), b: Generators.Tenancy.active_tenant()}
  end

  defp archive(tenant_id, tmp_dir) do
    run =
      Ash.create!(ExportRun, %{tenant_id: tenant_id}, action: :before_purge, authorize?: false)

    capture_log(fn -> assert :ok = Export.run(run.id) end)

    path = Path.join([tmp_dir, run.id, "archive.zip"])
    {:ok, files} = :zip.unzip(String.to_charlist(path), [:memory])
    files = Map.new(files, fn {name, body} -> {to_string(name), body} end)
    {files, Jason.decode!(files["manifest.json"])}
  end

  defp lines(body), do: body |> String.split("\n", trim: true) |> Enum.map(&Jason.decode!/1)

  defp count(table, tenant_id) do
    %{rows: [[count]]} =
      TestRepo.query!(~s{SELECT count(*) FROM "#{table}" WHERE "tenant_id" = $1}, [
        Ecto.UUID.dump!(tenant_id)
      ])

    count
  end

  defp counters(tenant, uses) do
    {user, _password} = Generators.Accounts.confirmed_user()

    for n <- uses do
      token =
        Ash.Seed.seed!(Lagrange.Accounts.ApiToken, %{
          tenant_id: tenant.id,
          user_id: user.id,
          name: "token #{n}",
          prefix: "lgr_#{System.unique_integer([:positive])}",
          secret_hash: :crypto.strong_rand_bytes(32)
        })

      Ash.Seed.seed!(TokenCounter, %{api_token_id: token.id, tenant_id: tenant.id, uses: n})
    end
  end

  defp offboarded_notes(tenant, count) do
    for n <- 1..count do
      Ash.Seed.seed!(ProductOffboardedNote, %{tenant_id: tenant.id, body: "note #{n}"})
    end
  end

  @tag scenario: "tenancy/FR-035/S1"
  test "declared content leaves with its organization", %{a: a, b: b, tmp_dir: tmp_dir} do
    counters(a, [1, 2])
    counters(b, [3])

    {files, manifest} = archive(a.id, tmp_dir)

    exported = lines(files["test_token_counters.jsonl"])
    assert Enum.map(exported, & &1["tenant_id"]) == [a.id, a.id]
    assert Enum.sort(Enum.map(exported, & &1["uses"])) == [1, 2]
    assert manifest["resources"]["test_token_counters"] == 2

    b_before = count("test_token_counters", b.id)
    assert {:ok, _counts} = Purge.run(a.id)

    assert count("test_token_counters", a.id) == 0
    assert count("test_token_counters", b.id) == b_before
  end

  @tag scenario: "tenancy/FR-035/S2"
  test "content the product offboards stays out of the platform's offboarding",
       %{a: a, b: b, tmp_dir: tmp_dir} do
    offboarded_notes(a, 3)
    offboarded_notes(b, 1)
    table = AshPostgres.DataLayer.Info.table(ProductOffboardedNote)

    assert Map.has_key?(Content.product_offboarded(), table)
    refute Enum.any?(Purge.steps(), &match?({ProductOffboardedNote, _key, _children}, &1))

    {files, manifest} = archive(a.id, tmp_dir)

    refute Map.has_key?(files, "#{table}.jsonl")
    refute Map.has_key?(manifest["resources"], table)
    refute Map.has_key?(manifest["skipped"], table)

    a_before = count(table, a.id)
    assert a_before == 3
    assert {:ok, counts} = Purge.run(a.id)

    refute Map.has_key?(counts, table)
    assert count(table, a.id) == a_before
    assert count(table, b.id) == 1

    assert Enum.any?(
             AshPostgres.DataLayer.Info.custom_statements(ProductOffboardedNote),
             &(&1.name == Lagrange.Resource.RowLevelSecurity.statement())
           ),
           "the product-offboarded fixture lost its derived `lagrange_tenant_policy` statement"
  end
end
