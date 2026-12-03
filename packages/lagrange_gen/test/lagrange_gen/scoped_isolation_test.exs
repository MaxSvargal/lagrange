defmodule LagrangeGen.ScopedIsolationTest do
  @moduledoc """
  `platform/FR-250` S1 to S3: a generated organization-scoped resource carries
  `Lagrange.Resource`, and the snapshot the migration generator writes for it
  holds the derived tenant policy.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Resource.RowLevelSecurity
  alias LagrangeGen.Plan

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fields [%{"name" => "title", "type" => "string", "required" => true}]
  @extension ",\n    extensions: [Lagrange.Resource]"
  @block ~r/\n  tenant_isolation do\n.*?\n  end\n/s

  defp render do
    app = "iso#{System.unique_integer([:positive])}"

    files =
      %{
        "render" => "live",
        "entities" => [%{"name" => "Deal", "scope" => "organization", "fields" => @fields}],
        "operations" => [
          %{
            "slug" => "create_deal",
            "entity" => "Deal",
            "kind" => "create",
            "inputs" => ["title"]
          },
          %{
            "slug" => "update_deal",
            "entity" => "Deal",
            "kind" => "update",
            "inputs" => ["title"]
          },
          %{"slug" => "delete_deal", "entity" => "Deal", "kind" => "delete"}
        ]
      }
      |> Plan.new()
      |> Plan.render(app: app)

    {app, files}
  end

  defp resource_path(app), do: "lib/#{app}/content/deal.ex"

  defp stubs(app) do
    checks = Macro.camelize(app) <> ".Accounts.Checks"

    for check <- ~w(Member Role), into: %{} do
      {"test/stubs/#{String.downcase(check)}.ex",
       """
       defmodule #{checks}.#{check} do
         use Ash.Policy.SimpleCheck

         @impl true
         def describe(_opts), do: "a stub of the generated #{check} check"

         @impl true
         def match?(_actor, _context, _opts), do: false
       end
       """}
    end
  end

  defp compile!(dir, app, files) do
    sources =
      Map.merge(
        stubs(app),
        Map.take(files, ["lib/#{app}/repo.ex", "lib/#{app}/content.ex", resource_path(app)])
      )

    paths =
      for {path, source} <- sources do
        target = Path.join(dir, path)
        File.mkdir_p!(Path.dirname(target))
        File.write!(target, source)
        target
      end

    assert {:ok, _modules, _diagnostics} =
             Kernel.ParallelCompiler.compile(paths, return_diagnostics: true)

    root = Macro.camelize(app)
    {Module.concat([root, Content, Deal]), Module.concat([root, Content])}
  end

  defp generate!(dir, files, domain) do
    snapshots = Path.join(dir, "priv/resource_snapshots")
    migrations = Path.join(dir, "priv/repo/migrations")
    extensions = Path.join(dir, LagrangeGen.Extensions.snapshot_path())
    File.mkdir_p!(Path.dirname(extensions))
    File.write!(extensions, files[LagrangeGen.Extensions.snapshot_path()])

    capture_io(fn ->
      AshPostgres.MigrationGenerator.generate([domain],
        snapshot_path: snapshots,
        migration_path: migrations,
        name: "sample",
        quiet: true,
        format: false
      )
    end)

    [snapshot] =
      for path <- Path.wildcard(Path.join(snapshots, "repo/deals/*.json")),
          do: Jason.decode!(File.read!(path))

    [migration] = Path.wildcard(Path.join(migrations, "*_sample.exs"))
    {snapshot, File.read!(migration)}
  end

  defp assert_policy!(snapshot) do
    name = Atom.to_string(RowLevelSecurity.statement())
    {up, down} = RowLevelSecurity.statements("deals", :organization_id, :uuid)
    statements = snapshot["custom_statements"] || []

    statement = Enum.find(statements, &(&1["name"] == name))

    assert statement,
           "the snapshot of deals has no #{name} statement on organization_id; it holds " <>
             inspect(Enum.map(statements, & &1["name"]))

    assert %{"up" => ^up, "down" => ^down} = statement
  end

  describe "platform/FR-250/S1" do
    @describetag scenario: "platform/FR-250/S1"

    @tag subject: "platform/FR-250/S1"
    test "the template names the extension and the isolation", %{tmp_dir: dir} do
      {app, files} = render()
      source = files[resource_path(app)]

      assert source =~ "extensions: [Lagrange.Resource]"
      assert source =~ "strategy :attribute"
      assert source =~ "attribute :organization_id"
      assert source =~ "isolated?(:by_check)"
      assert [_, reason] = Regex.run(~r/reason\("([^"]*)"\)/, source)
      assert String.trim(reason) != ""

      {module, _domain} = compile!(dir, app, files)

      assert module.__verify_spark_dsl__(module)
      assert Lagrange.Resource.Info.tenant_isolation_isolated?(module) == :by_check
      assert {:ok, ^reason} = Lagrange.Resource.Info.tenant_isolation_reason(module)
    end
  end

  describe "platform/FR-250/S2" do
    @describetag scenario: "platform/FR-250/S2"

    @tag subject: "platform/FR-250/S2"
    test "the generated snapshot carries the policy", %{tmp_dir: dir} do
      {app, files} = render()
      {_module, domain} = compile!(dir, app, files)
      {snapshot, migration} = generate!(dir, files, domain)

      assert_policy!(snapshot)

      [up, down] = String.split(migration, "def down", parts: 2)
      assert up =~ "CREATE POLICY #{RowLevelSecurity.policy()} ON"
      assert up =~ "organization_id"
      assert up =~ "current_setting('#{RowLevelSecurity.setting()}', true)"
      assert down =~ "DROP POLICY IF EXISTS #{RowLevelSecurity.policy()} ON"
    end
  end

  describe "platform/FR-250/S3" do
    @describetag scenario: "platform/FR-250/S3"

    @tag subject: "platform/FR-250/S3"
    test "a template without the extension fails the sample", %{tmp_dir: dir} do
      {app, files} = render()
      path = resource_path(app)
      source = files[path]
      assert source =~ @extension
      assert source =~ @block

      bare = source |> String.replace(@extension, "") |> String.replace(@block, "\n")
      refute bare =~ "Lagrange.Resource"

      {_module, domain} = compile!(dir, app, Map.put(files, path, bare))
      {snapshot, _migration} = generate!(dir, files, domain)

      error = assert_raise ExUnit.AssertionError, fn -> assert_policy!(snapshot) end
      assert error.message =~ Atom.to_string(RowLevelSecurity.statement())
    end
  end
end
