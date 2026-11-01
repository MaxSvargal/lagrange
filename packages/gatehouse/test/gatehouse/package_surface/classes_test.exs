defmodule Gatehouse.PackageSurface.ClassesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface

  @moduletag :tmp_dir

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    path
  end

  defp project(tmp, settings) do
    write(
      tmp,
      ".gatehouse.exs",
      "[package_surface: #{inspect([packages: "packages/*", consumers: ["packages/*"]] ++ settings)}]\n"
    )
  end

  defp package(tmp, name, files, opts) do
    root = Path.join(tmp, "packages/#{name}")
    write(root, "mix.exs", "defmodule #{Macro.camelize(name)}.MixProject do\nend\n")
    paths = for {rel, body} <- files, do: write(root, rel, body)
    if baseline = opts[:baseline], do: write(root, "surface.baseline", baseline)

    if opts[:compile] do
      ebin = Path.join(root, "_build/test/lib/#{name}/ebin")
      File.mkdir_p!(ebin)
      Code.put_compiler_option(:debug_info, true)

      {:ok, _modules, _diagnostics} =
        Kernel.ParallelCompiler.compile_to_path(paths, ebin, return_diagnostics: true)
    end

    root
  end

  defp class(tmp, package, mfa) do
    uses = PackageSurface.contexts(tmp) |> Map.fetch!(Path.join(tmp, "packages/#{package}"))
    PackageSurface.classes(Path.join(tmp, "packages/#{package}"), uses)[mfa][:class]
  end

  @tag subject: "testing/FR-305/S1/an-aliased-call-counts"
  test "a call through an alias a `use` sets is cross-package and needs no row",
       %{tmp_dir: tmp} do
    project(tmp, [])

    package(
      tmp,
      "fr305a_pkg",
      [
        {"lib/rates.ex", "defmodule Fr305A.Rates do\n  def lookup, do: :ok\nend\n"},
        {"lib/using.ex",
         "defmodule Fr305A.Using do\n  defmacro __using__(_), do: quote(do: alias(Fr305A.Rates))\nend\n"}
      ],
      baseline: "",
      compile: true
    )

    app = [
      {"lib/app.ex",
       "defmodule Fr305A.App do\n  use Fr305A.Using\n  def go, do: Rates.lookup()\nend\n"}
    ]

    package(tmp, "fr305a_app", app, baseline: "", compile: true)

    assert class(tmp, "fr305a_pkg", {Fr305A.Rates, :lookup, 0}) == :cross_package
    assert {:warned, _} = PackageSurface.main([], tmp)

    File.rm_rf!(Path.join(tmp, "packages/fr305a_app/_build"))
    assert class(tmp, "fr305a_pkg", {Fr305A.Rates, :lookup, 0}) == :dead
  end

  @tag subject: "testing/FR-305/S2/an-own-package-function-must-be-hidden"
  test "a documented function only its own package calls fails, suggesting `@doc false`",
       %{tmp_dir: tmp} do
    project(tmp, [])

    package(
      tmp,
      "fr305b_pkg",
      [
        {"lib/pkg.ex", "defmodule Fr305B.Pkg do\n  def helper, do: :ok\nend\n"},
        {"lib/user.ex",
         "defmodule Fr305B.User do\n  @doc false\n  def go, do: Fr305B.Pkg.helper()\nend\n"}
      ],
      baseline: ""
    )

    error = assert_raise Mix.Error, fn -> PackageSurface.main([], tmp) end
    assert error.message =~ "Fr305B.Pkg.helper/0 is documented and only its own package calls it"
    assert error.message =~ "add `@doc false`"

    write(
      tmp,
      "packages/fr305b_pkg/lib/pkg.ex",
      "defmodule Fr305B.Pkg do\n  @doc false\n  def helper, do: :ok\nend\n"
    )

    assert PackageSurface.main([], tmp) == :ok
  end

  @tag subject: "testing/FR-305/S3/a-behaviour-callback-is-not-dead"
  test "a callback of a behaviour in `callbacks:` is a callback with no row", %{tmp_dir: tmp} do
    project(tmp, callbacks: [Fr305C.Secret])

    package(
      tmp,
      "fr305c_pkg",
      [
        {"lib/secret.ex",
         "defmodule Fr305C.Secret do\n  @callback secret_for(term()) :: term()\nend\n"},
        {"lib/secrets.ex",
         "defmodule Fr305C.Secrets do\n  @behaviour Fr305C.Secret\n  def secret_for(_path), do: :ok\n  def other, do: :ok\nend\n"}
      ],
      baseline: "dead Fr305C.Secrets.other/0\n",
      compile: true
    )

    assert class(tmp, "fr305c_pkg", {Fr305C.Secrets, :secret_for, 1}) == :callback
    assert class(tmp, "fr305c_pkg", {Fr305C.Secrets, :other, 0}) == :dead
    assert PackageSurface.main([], tmp) == :ok
  end

  test "a function only a product calls keeps its product row without the product checkout",
       %{tmp_dir: tmp} do
    project(tmp, products: ["tmp/canary/*"])

    package(
      tmp,
      "fr305d_pkg",
      [{"lib/pkg.ex", "defmodule Fr305D.Pkg do\n  def only_product, do: :ok\nend\n"}],
      baseline: ""
    )

    write(tmp, "tmp/canary/shop/mix.exs", "defmodule Shop.MixProject do\nend\n")

    write(
      tmp,
      "tmp/canary/shop/lib/shop.ex",
      "defmodule Shop do\n  def go, do: Fr305D.Pkg.only_product()\nend\n"
    )

    assert class(tmp, "fr305d_pkg", {Fr305D.Pkg, :only_product, 0}) == :product
    PackageSurface.main(["--write"], tmp)

    assert File.read!(Path.join(tmp, "packages/fr305d_pkg/surface.baseline")) =~
             "product Fr305D.Pkg.only_product/0"

    File.rm_rf!(Path.join(tmp, "tmp/canary"))
    assert class(tmp, "fr305d_pkg", {Fr305D.Pkg, :only_product, 0}) == :product
    assert {:warned, _} = PackageSurface.main([], tmp)
    assert_received {:mix_shell, :info, [report]} when is_binary(report)
    assert Enum.any?(drain([report]), &(&1 =~ "product rows unverified: 1"))
  end

  test "a product row stays unverified while a product checkout lacks the product lock entry",
       %{tmp_dir: tmp} do
    project(tmp, products: ["tmp/canary/*"], product_lock: :framework)

    package(
      tmp,
      "fr305e_pkg",
      [{"lib/pkg.ex", "defmodule Fr305E.Pkg do\n  def only_product, do: :ok\nend\n"}],
      baseline: "product Fr305E.Pkg.only_product/0\n"
    )

    lock = ~s(%{"framework": {:git, "https://example.test/framework.git", "abc", []}}\n)

    for shop <- ~w(shop other) do
      write(
        tmp,
        "tmp/canary/#{shop}/mix.exs",
        "defmodule #{Macro.camelize(shop)}.MixProject do\nend\n"
      )

      write(
        tmp,
        "tmp/canary/#{shop}/lib/#{shop}.ex",
        "defmodule #{Macro.camelize(shop)} do\nend\n"
      )
    end

    write(tmp, "tmp/canary/shop/mix.lock", lock)

    write(
      tmp,
      "tmp/canary/shop/lib/shop.ex",
      "defmodule Shop do\n  def go, do: Fr305E.Pkg.only_product()\nend\n"
    )

    write(tmp, "tmp/canary/other/mix.lock", "%{}\n")
    assert class(tmp, "fr305e_pkg", {Fr305E.Pkg, :only_product, 0}) == :product

    write(tmp, "tmp/canary/other/mix.lock", lock)
    File.rm!(Path.join(tmp, "tmp/canary/shop/lib/shop.ex"))
    assert class(tmp, "fr305e_pkg", {Fr305E.Pkg, :only_product, 0}) == :dead
  end

  @tag subject: "testing/FR-305/S4/a-product-checkout-leaves-the-verdict-alone"
  test "what a product checkout holds is reported and leaves the verdict alone",
       %{tmp_dir: tmp} do
    project(tmp, products: ["tmp/canary/*"])

    pkg =
      package(
        tmp,
        "fr305f_pkg",
        [
          {"lib/pkg.ex",
           """
           defmodule Fr305F.Pkg do
             @doc "Called by no one here."
             def adopted, do: :ok
             @doc "Called here, and once by a product."
             def dropped, do: local()
             @doc "Called by the function above."
             def local, do: :ok
           end
           """}
        ],
        baseline:
          "dead Fr305F.Pkg.adopted/0\nproduct Fr305F.Pkg.dropped/0\nproduct Fr305F.Pkg.local/0\n",
        compile: true
      )

    assert {:warned, _} = PackageSurface.main([], tmp)

    write(tmp, "tmp/canary/shop/mix.exs", "defmodule Shop.MixProject do\nend\n")

    write(
      tmp,
      "tmp/canary/shop/lib/shop.ex",
      "defmodule Shop do\n  def go, do: Fr305F.Pkg.adopted()\nend\n"
    )

    assert {:warned, _} = PackageSurface.main([], tmp)
    report = Enum.join(drain([]), "\n")
    assert report =~ "dead Fr305F.Pkg.adopted/0 no longer holds: it is product now"
    assert report =~ "product Fr305F.Pkg.dropped/0 no longer holds: it is dead now"
    assert report =~ "product Fr305F.Pkg.local/0 no longer holds: it is own-package now"
    assert Gatehouse.PackageSurface.Check.findings(tmp) |> Enum.filter(& &1.blocking) == []

    File.write!(
      Path.join(pkg, "surface.baseline"),
      "dead Fr305F.Pkg.gone/0\ndead Fr305F.Pkg.adopted/0\nproduct Fr305F.Pkg.dropped/0\nproduct Fr305F.Pkg.local/0\n"
    )

    assert_raise Mix.Error, ~r/dead Fr305F\.Pkg\.gone\/0 no longer holds/, fn ->
      PackageSurface.main([], tmp)
    end
  end

  defp drain(acc) do
    receive do
      {:mix_shell, :info, [message]} -> drain([message | acc])
    after
      0 -> acc
    end
  end
end
