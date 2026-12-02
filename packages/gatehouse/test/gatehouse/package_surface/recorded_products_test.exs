defmodule Gatehouse.PackageSurface.RecordedProductsTest do
  @moduledoc "The surface check reads each product at a recorded commit (`testing/FR-1022`)."
  # The Mix shell is one per VM.
  use ExUnit.Case, async: false

  alias Gatehouse.{GitFixture, PackageSurface}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

    source = Path.join(tmp, "shop_src")
    File.mkdir_p!(source)

    GitFixture.repo!(source, %{
      "mix.exs" => "defmodule Shop.MixProject do\nend\n",
      "lib/shop.ex" => "defmodule Shop do\n  def go, do: :ok\nend\n"
    })

    root = Path.join(tmp, "repo")
    File.mkdir_p!(root)
    %{root: root, source: source}
  end

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    path
  end

  defp head(dir), do: dir |> GitFixture.git!(["rev-parse", "HEAD"]) |> String.trim()

  defp project(root, source, commit) do
    write(root, "canary.exs", "%{shop: [git: #{inspect(source)}, ref: \"main\"]}\n")

    write(root, ".gatehouse.exs", """
    [
      package_surface: [
        packages: "packages/*",
        consumers: ["packages/*"],
        products: [
          shop: "#{commit}"
        ],
        product_sources: "canary.exs"
      ]
    ]
    """)
  end

  defp package(root, baseline) do
    dir = Path.join(root, "packages/fr1022_pkg")
    write(dir, "mix.exs", "defmodule Fr1022Pkg.MixProject do\nend\n")

    path =
      write(dir, "lib/pkg.ex", """
      defmodule Fr1022.Pkg do
        @doc "Called by the product only."
        def adopted, do: :ok
      end
      """)

    write(dir, "surface.baseline", baseline)
    ebin = Path.join(dir, "_build/test/lib/fr1022_pkg/ebin")
    File.mkdir_p!(ebin)
    Code.put_compiler_option(:debug_info, true)
    {:ok, _, _} = Kernel.ParallelCompiler.compile_to_path([path], ebin, return_diagnostics: true)
    dir
  end

  defp lines do
    for {:mix_shell, :info, [line]} <- drain([]), do: IO.iodata_to_binary(line)
  end

  defp drain(acc) do
    receive do
      message -> drain([message | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp calls_adopted!(source) do
    GitFixture.put!(
      source,
      "lib/shop.ex",
      "defmodule Shop do\n  def go, do: Fr1022.Pkg.adopted()\nend\n"
    )

    GitFixture.commit!(source, "call adopted")
    head(source)
  end

  @tag subject: "testing/FR-1022/S1"
  test "a moved canary copy leaves the verdict and the named commit alone", %{
    root: root,
    source: source
  } do
    commit = head(source)
    project(root, source, commit)
    package(root, "dead Fr1022.Pkg.adopted/0\n")
    write(root, "tmp/canary/shop/mix.exs", "defmodule Shop.MixProject do\nend\n")

    first = PackageSurface.main([], root)
    first_lines = lines()

    write(
      root,
      "tmp/canary/shop/lib/shop.ex",
      "defmodule Shop do\n  def go, do: Fr1022.Pkg.adopted()\nend\n"
    )

    assert PackageSurface.main([], root) == first
    assert first == :ok
    assert "package_surface: products: shop@#{commit}" in first_lines
    assert "package_surface: products: shop@#{commit}" in lines()
  end

  @tag subject: "testing/FR-1022/S2"
  test "a dead row the recorded product calls fails naming the function, the product and the commit",
       %{root: root, source: source} do
    commit = calls_adopted!(source)
    project(root, source, commit)
    package(root, "dead Fr1022.Pkg.adopted/0\n")

    error = assert_raise Mix.Error, fn -> PackageSurface.main([], root) end
    assert error.message =~ "dead Fr1022.Pkg.adopted/0 no longer holds"
    assert error.message =~ "shop@#{commit}"
  end

  @tag subject: "testing/FR-1022/S3"
  test "the bump moves one product's commit to the head of its branch", %{
    root: root,
    source: source
  } do
    old = head(source)
    project(root, source, old)
    before = File.read!(Path.join(root, ".gatehouse.exs"))
    new = calls_adopted!(source)

    assert PackageSurface.bump("shop", root) == new
    after_bump = File.read!(Path.join(root, ".gatehouse.exs"))

    assert List.myers_difference(String.split(before, "\n"), String.split(after_bump, "\n"))
           |> Keyword.get_values(:ins) == [[~s(      shop: "#{new}")]]
  end

  @tag subject: "testing/FR-1022/S4"
  test "an unfetchable commit skips the product's rows and still checks the package", %{
    root: root,
    source: source
  } do
    missing = String.duplicate("0", 40)
    project(root, source, missing)
    package(root, "dead Fr1022.Pkg.gone/0\n")

    error = assert_raise Mix.Error, fn -> PackageSurface.main([], root) end
    assert error.message =~ "dead Fr1022.Pkg.gone/0 no longer holds"
    assert Enum.any?(lines(), &(&1 =~ "package_surface: shop@#{missing} skipped"))
    refute File.exists?(Path.join(root, "tmp/surface/shop@#{missing}"))
  end
end
