defmodule Ops.TemplateSeedTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @kernel "packages/lagrange_kernel"

  defp kernel(root, deps, config \\ nil) do
    dir = Path.join(root, @kernel)
    File.mkdir_p!(Path.join(dir, "config"))
    module = "TemplateSeed#{System.unique_integer([:positive])}.MixProject"

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{module} do
      use Mix.Project
      def project, do: [app: :lagrange_kernel, version: "0.1.0", deps: #{inspect(deps)}]
    end
    """)

    if config, do: File.write!(Path.join(dir, "config/config.exs"), config)
  end

  defp built(root, dep, finished? \\ true) do
    ebin = Path.join([root, @kernel, "_build/test/lib", dep, "ebin"])
    File.mkdir_p!(ebin)
    File.write!(Path.join(ebin, "#{dep}.beam"), "built")
    if finished?, do: File.write!(Path.join(ebin, "#{dep}.app"), "")
  end

  defp template(root), do: Path.join(root, "#{@kernel}/_build/template/lib")

  defp test_build(root) do
    lib = Path.join(root, "#{@kernel}/_build/test/lib")
    for file <- Path.wildcard(Path.join(lib, "**"), match_dot: true), do: {file, File.read(file)}
  end

  @tag scenario: "testing/FR-1042/S1"
  test "testing/FR-1042/S1 a first template build finds every finished Hex dependency built", %{
    tmp_dir: root
  } do
    kernel(root, [{:jason, "~> 1.0"}, {:decimal, "~> 2.0"}])
    built(root, "jason")
    built(root, "decimal")
    before = test_build(root)

    assert :ok = Ops.Lanes.seed_template(root)

    assert File.ls!(template(root)) |> Enum.sort() == ["decimal", "jason"]
    assert File.read!(Path.join(template(root), "jason/ebin/jason.beam")) == "built"
    assert test_build(root) == before
  end

  @tag scenario: "testing/FR-1042/S2"
  test "testing/FR-1042/S2 a dependency the test build is still compiling is not seeded", %{
    tmp_dir: root
  } do
    kernel(root, [{:jason, "~> 1.0"}, {:decimal, "~> 2.0"}])
    built(root, "jason", false)
    built(root, "decimal")

    assert :ok = Ops.Lanes.seed_template(root)

    assert File.ls!(template(root)) == ["decimal"]
  end

  @tag scenario: "testing/FR-1042/S3"
  test "testing/FR-1042/S3 a dependency the package's config/ configures is not seeded", %{
    tmp_dir: root
  } do
    kernel(
      root,
      [{:jason, "~> 1.0"}, {:decimal, "~> 2.0"}],
      "import Config\nconfig :jason, x: 1\n"
    )

    built(root, "jason")
    built(root, "decimal")

    assert :ok = Ops.Lanes.seed_template(root)

    assert File.ls!(template(root)) == ["decimal"]
  end
end
