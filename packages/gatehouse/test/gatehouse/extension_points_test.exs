defmodule Gatehouse.ExtensionPointsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.ExtensionPoints

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @whole """
  id: "platform/FR-0001",
  contributors: [:product],
  merge: :append,
  tier: :extension,
  contract_test: Kernel,
  since: "1.0"
  """

  defp package(dir, name, files) do
    root = Path.join(dir, "packages/#{name}")
    File.mkdir_p!(root)
    File.write!(Path.join(root, "mix.exs"), "[app: :#{name}]\n")
    File.write!(Path.join(root, "api.snapshot"), "")

    paths =
      for {rel, body} <- files do
        path = Path.join(root, rel)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, body)
        path
      end

    ebin = Path.join(root, "_build/#{Mix.env()}/lib/#{name}/ebin")
    File.mkdir_p!(ebin)
    Code.put_compiler_option(:docs, true)

    {:ok, _modules, _diagnostics} =
      Kernel.ParallelCompiler.compile_to_path(paths, ebin, return_diagnostics: true)

    {root, ebin}
  end

  defp spec(dir, ids) do
    path = Path.join(dir, "openspec/specs/platform/spec.md")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Enum.map_join(ids, "\n", &"### Requirement: `#{&1}` - a point\n"))
  end

  defp findings(dir, name, source) do
    {root, ebin} = package(dir, name, %{"lib/fixture.ex" => source})
    points = ExtensionPoints.read([{root, ebin}])

    ExtensionPoints.declaration_findings(
      points,
      ExtensionPoints.requirement_ids(dir),
      MapSet.new()
    )
  end

  @tag scenario: "platform/FR-265/S1"
  test "a point with no contract test is refused", %{tmp_dir: dir} do
    spec(dir, ["platform/FR-0001"])

    [finding] =
      findings(dir, "fr265s1", """
      defmodule Fr265S1.Contract do
        @moduledoc tier: :extension
        @doc extension_point: [id: "platform/FR-0001", contributors: [:package], merge: :append, tier: :extension, since: "1.0"]
        @callback packages() :: [String.t()]
      end
      """)

    assert finding.message =~ "Fr265S1.Contract.packages/0"
    assert finding.message =~ "contract_test"
  end

  @tag scenario: "platform/FR-265/S2"
  test "a point citing an unknown requirement is refused", %{tmp_dir: dir} do
    spec(dir, ["platform/FR-0001"])

    [finding] =
      findings(dir, "fr265s2", """
      defmodule Fr265S2.Contract do
        @moduledoc tier: :extension
        @doc extension_point: [#{String.replace(@whole, "platform/FR-0001", "fixture-platform/FR-9999")}]
        @callback packages() :: [String.t()]
      end
      """)

    assert finding.message =~ "Fr265S2.Contract.packages/0"
    assert finding.message =~ "`id`"
    assert finding.message =~ "fixture-platform/FR-9999"
  end

  @tag scenario: "platform/FR-265/S3"
  test "a point on an internal module is refused", %{tmp_dir: dir} do
    spec(dir, ["platform/FR-0001"])

    [finding] =
      findings(dir, "fr265s3", """
      defmodule Fr265S3.Settings do
        @moduledoc tier: :internal
        @doc extension_point: [#{@whole}]
        def forbidden_chars(settings), do: Keyword.get(settings, :forbid_chars, [])
      end
      """)

    assert finding.message =~ "Fr265S3.Settings"
    assert finding.message =~ "must be public or extension tier"
  end

  test "a whole declaration passes", %{tmp_dir: dir} do
    spec(dir, ["platform/FR-0001"])

    assert findings(dir, "fr265whole", """
           defmodule Fr265Whole.Contract do
             @moduledoc tier: :extension
             @doc extension_point: [#{@whole}]
             @callback packages() :: [String.t()]
           end
           """) == []
  end

  test "a package with no points passes unchanged", %{tmp_dir: dir} do
    package(dir, "fr265none", %{
      "lib/plain.ex" => """
      defmodule Fr265None.Plain do
        @moduledoc tier: :public
        @doc "Plain."
        def plain, do: :ok
      end
      """
    })

    assert ExtensionPoints.findings(dir) == []
  end

  defp contributing_product(dir, test) do
    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(Path.join(dir, "lib/packages.ex"), """
    defmodule Product.Packages do
      @behaviour Fr267.Contract
      def packages, do: ["qpdf"]
    end
    """)

    if test do
      File.mkdir_p!(Path.join(dir, "test"))
      File.write!(Path.join(dir, "test/packages_test.exs"), test)
    end

    point = %{
      module: Fr267.Contract,
      kind: :callback,
      name: :packages,
      arity: 0,
      package: "fr267",
      declaration: [id: "platform/FR-0001", contract_test: Fr267.PointCase]
    }

    ExtensionPoints.contribution_findings(dir, [point])
  end

  @tag scenario: "platform/FR-267/S2"
  test "a contribution with no contract test is reported", %{tmp_dir: dir} do
    [finding] = contributing_product(dir, nil)

    assert finding.file == "lib/packages.ex"
    assert finding.message =~ "Fr267.Contract.packages/0"
    assert finding.message =~ "Fr267.PointCase"
  end

  test "a test naming the point without its case proves nothing", %{tmp_dir: dir} do
    assert [_] =
             contributing_product(
               dir,
               "assert Product.Packages.packages() == [\"qpdf\"] # :packages\n"
             )
  end

  test "a test running the point's case proves the contribution", %{tmp_dir: dir} do
    assert contributing_product(
             dir,
             "Fr267.PointCase.assert_contribution(point: :packages, contribution: [\"qpdf\"])\n"
           ) == []
  end
end
