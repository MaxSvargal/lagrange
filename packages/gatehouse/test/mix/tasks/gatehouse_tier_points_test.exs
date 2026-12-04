defmodule Mix.Tasks.GatehouseTierPointsTest do
  @moduledoc "`platform/FR-268/S1` and `S2`: `mix gatehouse.tier --points` lists the points from code."
  use ExUnit.Case, async: true

  alias Gatehouse.Tier

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp package(dir, name, source) do
    root = Path.join(dir, "packages/#{name}")
    File.mkdir_p!(Path.join(root, "lib"))
    File.write!(Path.join(root, "mix.exs"), "[app: :#{name}]\n")
    File.write!(Path.join(root, "api.snapshot"), "")
    path = Path.join(root, "lib/contract.ex")
    File.write!(path, source)

    ebin = Path.join(root, "_build/#{Mix.env()}/lib/#{name}/ebin")
    File.mkdir_p!(ebin)
    Code.put_compiler_option(:docs, true)

    {:ok, _modules, _diagnostics} =
      Kernel.ParallelCompiler.compile_to_path([path], ebin, return_diagnostics: true)

    root
  end

  defp fixtures(dir) do
    spec = Path.join(dir, "openspec/specs/platform/spec.md")
    File.mkdir_p!(Path.dirname(spec))

    File.write!(spec, """
    ### Requirement: `platform/FR-0001` - host packages a product adds

    ### Requirement: `platform/FR-0002` - routes a product mounts
    """)

    [
      package(dir, "fr268hosts", """
      defmodule Fr268Hosts.Contract do
        @moduledoc tier: :extension
        @doc extension_point: [id: "platform/FR-0001", contributors: [:product, :host], merge: :append, tier: :extension, contract_test: Kernel, since: "1.1"]
        @callback packages() :: [String.t()]
      end
      """),
      package(dir, "fr268routes", """
      defmodule Fr268Routes.Contract do
        @moduledoc tier: :extension
        @doc extension_point: [id: "platform/FR-0002", contributors: [:package], merge: :single, override: [:product], tier: :public, contract_test: Kernel, since: "1.0", deprecated: [replacement: "Fr268Routes.Contract.mounts/0", removal_task: "drop-routes 2.1"]]
        @callback routes() :: [String.t()]
      end
      """)
    ]
  end

  @tag scenario: "platform/FR-268/S1"
  test "the catalog is read from code", %{tmp_dir: dir} do
    {version, body} = Tier.points_report(dir, packages: fixtures(dir), version: "1.1")

    assert version == "extension contract 1.1"

    assert body =~
             "fr268hosts  Fr268Hosts.Contract.packages/0  platform/FR-0001  host packages a product adds"

    assert body =~
             "contributors [:product, :host], merge append, tier extension, contract test Kernel, since 1.1"

    assert body =~ "fr268routes  Fr268Routes.Contract.routes/0  platform/FR-0002"
    assert body =~ "merge single, override [:product], tier public"
    assert body =~ "drop-routes 2.1"
    assert body =~ "Fr268Routes.Contract.mounts/0"
  end

  @tag scenario: "platform/FR-268/S2"
  test "the catalog prints as JSON and filters", %{tmp_dir: dir} do
    {version, body} =
      Tier.points_report(dir,
        packages: fixtures(dir),
        version: "1.1",
        json: true,
        search: "packages"
      )

    assert version == "extension contract 1.1"

    assert [row] = JSON.decode!(body)
    assert row["package"] == "fr268hosts"
    assert row["point"] == "Fr268Hosts.Contract.packages/0"
    assert row["id"] == "platform/FR-0001"
    assert row["title"] == "host packages a product adds"
    assert row["contributors"] == ["product", "host"]
    assert row["merge"] == "append"
    assert row["contract_test"] == "Kernel"
    assert row["since"] == "1.1"
  end

  test "a search matches a requirement title", %{tmp_dir: dir} do
    {_version, body} =
      Tier.points_report(dir,
        packages: fixtures(dir),
        version: "1.1",
        json: true,
        search: "mounts"
      )

    assert [%{"id" => "platform/FR-0002"}] = JSON.decode!(body)
  end

  test "without a contract version loaded the version is unknown", %{tmp_dir: dir} do
    {version, _body} = Tier.points_report(dir, packages: [])
    assert version =~ ~r/^extension contract \S+$/
  end
end
