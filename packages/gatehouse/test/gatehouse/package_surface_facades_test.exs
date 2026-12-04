defmodule Gatehouse.PackageSurfaceFacadesTest do
  @moduledoc "`testing/FR-1258`: a facade rule in `package_surface:` fails a call into a namespace from outside its facades."
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    path
  end

  defp project(tmp, name, settings, files) do
    write(
      tmp,
      ".gatehouse.exs",
      "[package_surface: #{inspect([packages: "packages/*", consumers: ["packages/*"]] ++ settings)}]\n"
    )

    root = Path.join(tmp, "packages/#{name}")
    write(root, "mix.exs", "defmodule #{Macro.camelize(name)}.MixProject do\nend\n")
    paths = for {rel, body} <- files, do: write(root, rel, body)
    ebin = Path.join(root, "_build/test/lib/#{name}/ebin")
    File.mkdir_p!(ebin)
    Code.put_compiler_option(:debug_info, true)

    {:ok, _modules, _diagnostics} =
      Kernel.ParallelCompiler.compile_to_path(paths, ebin, return_diagnostics: true)

    root
  end

  defp surface(tmp) do
    PackageSurface.main([], tmp)
    nil
  rescue
    error in Mix.Error -> error.message
  end

  @tag subject: "testing/FR-1258/S1/a-call-outside-a-facade-fails"
  test "a lib module outside the facades fails naming its file, line, call and facade",
       %{tmp_dir: tmp} do
    project(
      tmp,
      "fr1258a_shop",
      [
        facades: [Fr1258A.Resource],
        from: "Lagrange",
        routes: [{"Lagrange.Resource", Fr1258A.Resource}],
        default_route: Fr1258A.Platform
      ],
      [
        {"lib/web/page.ex",
         """
         defmodule Fr1258A.Web.Page do
           def show(id),
             do: Lagrange.Resource.get(id)
         end
         """},
        {"lib/web/other.ex",
         """
         defmodule Fr1258A.Web.Other do
           def list, do: Lagrange.ResourceX.list()
         end
         """}
      ]
    )

    message = surface(tmp)

    assert message =~
             "packages/fr1258a_shop/lib/web/page.ex:3: Fr1258A.Web.Page calls " <>
               "Lagrange.Resource.get/1; call it through Fr1258A.Resource"

    assert message =~ "Lagrange.ResourceX.list/0; call it through Fr1258A.Platform"
  end

  @tag subject: "testing/FR-1258/S2/a-facade-an-exempt-module-and-a-test-pass"
  test "a facade submodule, an exempt module and a test module report nothing",
       %{tmp_dir: tmp} do
    project(
      tmp,
      "fr1258b_shop",
      [
        facades: [Fr1258B.Resource],
        from: "Lagrange",
        exempt: [Fr1258B.Exempt],
        routes: [{"Lagrange.Resource", Fr1258B.Resource}]
      ],
      [
        {"lib/resource/post.ex",
         "defmodule Fr1258B.Resource.Post do\n  def get(id), do: Lagrange.Resource.get(id)\nend\n"},
        {"lib/exempt.ex",
         "defmodule Fr1258B.Exempt do\n  def get(id), do: Lagrange.Resource.get(id)\nend\n"},
        {"test/support/caller.ex",
         "defmodule Fr1258B.Caller do\n  def get(id), do: Lagrange.Resource.get(id)\nend\n"}
      ]
    )

    message = surface(tmp) || ""
    refute message =~ "facades:"
  end

  @tag subject: "testing/FR-1258/S3/a-capture-counts"
  test "a capture of a namespace function outside the facades fails", %{tmp_dir: tmp} do
    project(
      tmp,
      "fr1258c_shop",
      [facades: [Fr1258C.Resource], from: "Lagrange"],
      [
        {"lib/web/cap.ex",
         "defmodule Fr1258C.Web.Cap do\n  def getter, do: &Lagrange.Resource.get/1\nend\n"}
      ]
    )

    assert surface(tmp) =~
             "lib/web/cap.ex:2: Fr1258C.Web.Cap calls Lagrange.Resource.get/1; call it through its facade"
  end

  test "without `facades:` the step reads no facade rule", %{tmp_dir: tmp} do
    project(
      tmp,
      "fr1258d_shop",
      [],
      [
        {"lib/web/page.ex",
         "defmodule Fr1258D.Web.Page do\n  def show(id), do: Lagrange.Resource.get(id)\nend\n"}
      ]
    )

    refute (surface(tmp) || "") =~ "facades:"
  end
end
